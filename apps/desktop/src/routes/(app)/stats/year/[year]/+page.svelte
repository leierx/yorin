<script lang="ts">
  import { page } from '$app/state';
  import YearView from '$lib/stats/YearView.svelte';

  const year = $derived(Number(page.params.year) || new Date().getFullYear());
</script>

<YearView {year} />
