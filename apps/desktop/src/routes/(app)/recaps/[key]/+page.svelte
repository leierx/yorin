<script lang="ts">
  import { page } from '$app/state';
  import RecapView from '$lib/stats/RecapView.svelte';
</script>

<RecapView periodKey={page.params.key ?? ''} />
