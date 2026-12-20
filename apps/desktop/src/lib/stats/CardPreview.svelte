<script lang="ts">
  import { CARD, drawCard, type CardSpec } from './cardImage';

  /** The share card as it will be exported (drawn on a canvas), shown scaled down. */
  let { spec }: { spec: CardSpec } = $props();
  let canvas = $state<HTMLCanvasElement>();

  $effect(() => {
    if (!canvas) return;
    const ctx = canvas.getContext('2d');
    ctx?.clearRect(0, 0, canvas.width, canvas.height);
    ctx?.drawImage(drawCard(spec), 0, 0);
  });
</script>

<div class="card">
  <canvas
    bind:this={canvas}
    width={CARD.width * CARD.scale}
    height={CARD.height * CARD.scale}
    aria-label="{spec.kicker}: {spec.title}"
  ></canvas>
</div>

<style>
  .card {
    width: 100%;
    max-width: 320px;
    border-radius: var(--radius-xl);
    overflow: hidden;
    box-shadow: var(--shadow-2);
    line-height: 0;
  }
  canvas {
    width: 100%;
    height: auto;
  }
</style>
