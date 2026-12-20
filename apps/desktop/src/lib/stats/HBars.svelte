<script lang="ts">
  /** Horizontal bars with the name left and the value right (by source, genres, top series). */
  let {
    rows,
    color = 'var(--color-primary)',
  }: { rows: { name: string; value: number; label?: string }[]; color?: string } = $props();
  const max = $derived(Math.max(1, ...rows.map((r) => r.value)));
</script>

<ul>
  {#each rows as r (r.name)}
    <li>
      <span class="name" title={r.name}>{r.name}</span>
      <span class="track">
        <span class="fill" style:width="{(r.value / max) * 100}%" style:background={color}></span>
      </span>
      <span class="val t-caption">{r.label ?? r.value}</span>
    </li>
  {/each}
</ul>

<style>
  ul {
    list-style: none;
    margin: 0;
    padding: 0;
    display: flex;
    flex-direction: column;
    gap: 8px;
  }
  li {
    display: grid;
    grid-template-columns: minmax(80px, 150px) 1fr 56px;
    align-items: center;
    gap: 12px;
  }
  .name {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
    font-size: 13px;
  }
  .track {
    height: 10px;
    border-radius: 5px;
    background: var(--color-fill);
    overflow: hidden;
  }
  .fill {
    display: block;
    height: 100%;
    border-radius: 5px;
    min-width: 2px;
  }
  .val {
    text-align: right;
    font-variant-numeric: tabular-nums;
    color: var(--color-text-2);
  }
</style>
