<script lang="ts">
  import Copy from '@lucide/svelte/icons/copy';
  import Minus from '@lucide/svelte/icons/minus';
  import Plus from '@lucide/svelte/icons/plus';
  import ScanText from '@lucide/svelte/icons/scan-text';
  import { onMount, tick } from 'svelte';
  import { fade } from 'svelte/transition';
  import { keys } from '$lib/keys/scopes.svelte';
  import ProgressBar from '$lib/ds/components/ProgressBar.svelte';
  import { liveTextApi, type TextLine } from './api';
  import { clampZoom, fitFrame, fitScaleX, lineStyle } from './geometry';

  /**
   * Live text for one page (iOS `ReaderLiveText`): the page alone, fitted, zoomable 1 to 4, with its text laid
   * over it as a transparent layer you select and copy with the mouse and Ctrl or Cmd C. The text is read in
   * Rust, offline; the first time, the models download (a few MB) after a click.
   */
  let { src, page, onclose }: { src: string; page: number; onclose: () => void } = $props();

  type Phase = 'loading' | 'needsModels' | 'downloading' | 'analysing' | 'ready' | 'noText' | 'failed';
  let phase = $state<Phase>('loading');
  let problem = $state('');
  let progress = $state(0);
  let downloadMb = $state(12);
  let lines = $state.raw<TextLine[]>([]);
  let natural = $state({ w: 0, h: 0 });
  let imageReady = $state(false);
  let zoom = $state(1);
  let viewport = $state({ w: 0, h: 0 });
  let scales = $state<number[]>([]);
  let layer: HTMLElement | undefined = $state();

  const frame = $derived(fitFrame(natural.w, natural.h, viewport.w, viewport.h, zoom));
  const hint = $derived(
    {
      loading: 'Loading the page…',
      needsModels: 'Reading text needs a one-time download',
      downloading: 'Downloading the text models…',
      analysing: 'Looking for text…',
      ready: 'Select text with the mouse, then copy it with Ctrl or Cmd C',
      noText: 'No text found on this page',
      failed: problem || 'The page could not be read',
    }[phase],
  );

  async function read() {
    phase = 'analysing';
    try {
      const found = await liveTextApi.read(src);
      lines = found;
      phase = found.length ? 'ready' : 'noText';
      await tick();
      measure();
    } catch (e) {
      problem = (e as { message?: string })?.message ?? '';
      phase = 'failed';
    }
  }

  async function start() {
    try {
      const status = await liveTextApi.status();
      downloadMb = Math.round(status.downloadBytes / 1_000_000);
      if (status.ready) await read();
      else phase = 'needsModels';
    } catch (e) {
      problem = (e as { message?: string })?.message ?? '';
      phase = 'failed';
    }
  }

  async function download() {
    phase = 'downloading';
    progress = 0;
    try {
      await liveTextApi.download((f) => (progress = f));
      await read();
    } catch (e) {
      problem = (e as { message?: string })?.message ?? 'The download failed';
      phase = 'failed';
    }
  }

  /** Stretches each line's text to its box width, so selection handles follow the glyphs on the page. */
  function measure() {
    if (!layer) return;
    scales = lines.map((line, i) => {
      const el = layer?.children[i] as HTMLElement | undefined;
      const span = el?.firstElementChild as HTMLElement | null | undefined;
      return fitScaleX(span?.offsetWidth ?? 0, lineStyle(line, frame).width);
    });
  }
  $effect(() => {
    void frame.w;
    void lines;
    void tick().then(measure);
  });

  const copyAll = () => void navigator.clipboard?.writeText(lines.map((l) => l.text).join('\n'));
  const zoomBy = (d: number) => (zoom = clampZoom(Math.round((zoom + d) * 4) / 4));

  onMount(() => {
    void start();
    return keys.push(
      'reader-live-text',
      [
        { combo: 'Escape', run: onclose, inInputs: true },
        { combo: 'Mod+=', run: () => zoomBy(0.5) },
        { combo: 'Mod+-', run: () => zoomBy(-0.5) },
        { combo: 'Mod+0', run: () => (zoom = 1) },
      ],
      { modal: true },
    );
  });
</script>

<div class="live" role="dialog" aria-label="Select text" transition:fade={{ duration: 140 }}>
  <header>
    <div class="title">
      <ScanText size={16} strokeWidth={2.2} />
      <span>Page {page}</span>
    </div>
    <span class="hint" class:warn={phase === 'failed'} role="status">{hint}</span>
    <div class="tools">
      <button class="tool" aria-label="Zoom out" disabled={zoom <= 1} onclick={() => zoomBy(-0.5)}>
        <Minus size={15} strokeWidth={2.4} />
      </button>
      <span class="zoomv">{Math.round(zoom * 100)}%</span>
      <button class="tool" aria-label="Zoom in" disabled={zoom >= 4} onclick={() => zoomBy(0.5)}>
        <Plus size={15} strokeWidth={2.4} />
      </button>
      <button class="tool" aria-label="Copy all text" disabled={phase !== 'ready'} onclick={copyAll}>
        <Copy size={15} strokeWidth={2.2} />
      </button>
      <button class="done" onclick={onclose}>Done</button>
    </div>
  </header>

  <div class="view" bind:clientWidth={viewport.w} bind:clientHeight={viewport.h}>
    <div class="page" style:width="{frame.w}px" style:height="{frame.h}px" style:margin="auto">
      <img
        {src}
        alt=""
        crossorigin="anonymous"
        draggable="false"
        onload={(e) => {
          const img = e.currentTarget as HTMLImageElement;
          natural = { w: img.naturalWidth, h: img.naturalHeight };
          imageReady = true;
        }}
        onerror={() => {
          problem = 'The page could not be loaded';
          phase = 'failed';
        }}
      />
      {#if phase === 'ready' && imageReady}
        <div class="text" bind:this={layer} aria-label="Text on the page">
          {#each lines as line, i (i)}
            {@const s = lineStyle(line, frame)}
            <div
              class="line"
              style:left="{s.left}px"
              style:top="{s.top}px"
              style:width="{s.width}px"
              style:height="{s.height}px"
              style:font-size="{s.fontSize}px"
              style:line-height="{s.height}px"
            >
              <span style:transform="scaleX({scales[i] ?? 1})">{line.text}</span>
            </div>
          {/each}
        </div>
      {/if}
    </div>
  </div>

  {#if phase === 'needsModels' || phase === 'downloading'}
    <div class="card" role="group" aria-label="Text models">
      <ScanText size={26} strokeWidth={1.8} />
      <h2>Read the text on pages</h2>
      <p>
        Yorin recognises text on this device, with no account and no cloud. It needs two small models (about
        {downloadMb} MB), downloaded once and kept.
      </p>
      {#if phase === 'downloading'}
        <div class="bar"><ProgressBar value={progress} label="Download progress" height={6} /></div>
        <span class="pct">{Math.round(progress * 100)}%</span>
      {:else}
        <button class="primary" onclick={download}>Download {downloadMb} MB</button>
      {/if}
    </div>
  {/if}
  {#if phase === 'failed' && !imageReady}
    <div class="card"><h2>{problem}</h2></div>
  {/if}
</div>

<style>
  .live {
    position: absolute;
    inset: 0;
    z-index: 25;
    display: flex;
    flex-direction: column;
    background: #000;
    color: #fff;
  }
  header {
    display: flex;
    align-items: center;
    gap: 14px;
    padding: 10px 16px;
    background: rgb(28 28 30 / 0.85);
    box-shadow: inset 0 -1px 0 rgb(255 255 255 / 0.1);
  }
  .title {
    display: flex;
    align-items: center;
    gap: 8px;
    font-size: 14px;
    font-weight: 700;
  }
  .hint {
    flex: 1;
    font-size: 12px;
    color: rgb(255 255 255 / 0.6);
    text-align: center;
  }
  .hint.warn {
    color: var(--color-danger, #ff6b6b);
  }
  .tools {
    display: flex;
    align-items: center;
    gap: 6px;
  }
  .zoomv {
    min-width: 40px;
    text-align: center;
    font-size: 12px;
    font-variant-numeric: tabular-nums;
    color: rgb(255 255 255 / 0.7);
  }
  .tool,
  .done {
    border: 0;
    color: #fff;
    background: rgb(255 255 255 / 0.12);
    cursor: pointer;
    font: inherit;
  }
  .tool {
    display: grid;
    place-items: center;
    width: 30px;
    height: 30px;
    border-radius: var(--radius-md, 10px);
  }
  .tool:disabled {
    opacity: 0.35;
    cursor: default;
  }
  .done {
    margin-left: 6px;
    padding: 6px 14px;
    border-radius: var(--radius-md, 10px);
    font-size: 13px;
    font-weight: 600;
    background: var(--mode-accent, var(--color-primary));
    color: var(--mode-on, #fff);
  }
  .view {
    flex: 1;
    min-height: 0;
    overflow: auto;
    display: flex;
  }
  .page {
    position: relative;
    flex: none;
  }
  img {
    display: block;
    width: 100%;
    height: 100%;
    user-select: none;
    -webkit-user-drag: none;
  }
  .text {
    position: absolute;
    inset: 0;
    overflow: hidden;
    cursor: text;
  }
  .line {
    position: absolute;
    white-space: pre;
    color: transparent;
    user-select: text;
    -webkit-user-select: text;
    overflow: visible;
  }
  .line span {
    display: inline-block;
    transform-origin: left center;
  }
  .line span::selection {
    background: rgb(10 132 255 / 0.4);
    color: transparent;
  }
  .card {
    position: absolute;
    left: 50%;
    top: 50%;
    transform: translate(-50%, -50%);
    display: flex;
    flex-direction: column;
    align-items: center;
    gap: 8px;
    max-width: 340px;
    padding: 22px 26px;
    border-radius: var(--radius-xl, 22px);
    background: rgb(28 28 30 / 0.92);
    box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.12);
    text-align: center;
  }
  .card h2 {
    margin: 0;
    font-size: 17px;
    font-weight: 700;
  }
  .card p {
    margin: 0;
    font-size: 13px;
    color: rgb(255 255 255 / 0.65);
  }
  .bar {
    width: 100%;
    margin-top: 6px;
  }
  .pct {
    font-size: 12px;
    font-variant-numeric: tabular-nums;
    color: rgb(255 255 255 / 0.65);
  }
  .primary {
    margin-top: 8px;
    border: 0;
    border-radius: var(--radius-md, 10px);
    padding: 8px 16px;
    font: inherit;
    font-size: 13px;
    font-weight: 600;
    background: var(--mode-accent, var(--color-primary));
    color: var(--mode-on, #fff);
    cursor: pointer;
  }
</style>
