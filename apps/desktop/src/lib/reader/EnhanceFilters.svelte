<script lang="ts">
  import { ENHANCE_LEVELS, enhanceFilterId, enhanceKernel } from './enhance';

  /** The sharpening filters the "Enhance" pages refer to (`filter: url(#yorin-enhance-N)`), one per strength. */
  const levels = Array.from({ length: ENHANCE_LEVELS }, (_, i) => i + 1);
</script>

<svg class="defs" width="0" height="0" aria-hidden="true" focusable="false">
  <defs>
    {#each levels as level (level)}
      <filter
        id={enhanceFilterId(level)}
        color-interpolation-filters="sRGB"
        x="0"
        y="0"
        width="100%"
        height="100%"
      >
        <feConvolveMatrix
          order="3"
          kernelMatrix={enhanceKernel(level)}
          edgeMode="duplicate"
          preserveAlpha="true"
        />
      </filter>
    {/each}
  </defs>
</svg>

<style>
  .defs {
    position: absolute;
    pointer-events: none;
  }
</style>
