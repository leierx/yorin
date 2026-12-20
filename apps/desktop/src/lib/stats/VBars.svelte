<script lang="ts">
  /** Vertical bars with a label under each (hours, weekdays, weeks, days). `every` thins the labels. */
  let {
    bars,
    height = 120,
    every = 1,
    color = 'var(--color-primary)',
    label,
  }: {
    bars: { label: string; value: number; title?: string }[];
    height?: number;
    every?: number;
    color?: string;
    label: string;
  } = $props();
  const max = $derived(Math.max(1, ...bars.map((b) => b.value)));
</script>

<div class="chart" role="img" aria-label={label} style:--h="{height}px">
  {#each bars as b, i (i)}
    <div class="col" title={b.title ?? `${b.label}: ${b.value}`}>
      <div class="well">
        <span
          class="bar"
          style:height="{(b.value / max) * 100}%"
          style:background={color}
          class:zero={b.value === 0}
        ></span>
      </div>
      <span class="lab t-caption">{i % every === 0 ? b.label : ''}</span>
    </div>
  {/each}
</div>

<style>
  .chart {
    display: flex;
    gap: 3px;
    align-items: stretch;
  }
  .col {
    flex: 1;
    min-width: 0;
    display: flex;
    flex-direction: column;
    gap: 4px;
  }
  .well {
    height: var(--h);
    display: flex;
    align-items: flex-end;
  }
  .bar {
    width: 100%;
    border-radius: 3px 3px 1px 1px;
    min-height: 2px;
  }
  .bar.zero {
    background: var(--color-fill) !important;
  }
  .lab {
    text-align: center;
    color: var(--color-text-3);
    white-space: nowrap;
    overflow: visible;
    font-size: 10px;
    height: 12px;
  }
</style>
