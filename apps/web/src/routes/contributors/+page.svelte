<script lang="ts">
  import Seo from '$lib/components/Seo.svelte';
  import { links } from '$lib/site.ts';
  import contributorsFile from '../../../../../contracts/contributors.json';
  import { groupContributors, parseContributors, platformName } from '$lib/contributors.ts';

  // Built from the same file as the apps, at build time; the apps also refresh it at runtime, this page does not.
  const groups = groupContributors(parseContributors(contributorsFile) ?? []);
  const people = [
    { id: 'code', title: 'Code', list: groups.code },
    { id: 'ideas', title: 'Ideas and reports', list: groups.ideas },
  ].filter((g) => g.list.length);
</script>

<Seo
  title="Contributors"
  path="/contributors"
  description="The people who wrote code for Yorin or gave it an idea."
  image="/og-contributors.png"
  imageAlt="Yorin contributors card"
/>

<div class="container page">
  <header class="head">
    <p class="eyebrow">Contributors</p>
    <h1>The people behind Yorin</h1>
    <p class="lede">The people who wrote code for Yorin or gave it an idea.</p>
  </header>

  <section class="group" aria-labelledby="g-core">
    <h2 id="g-core">Core team</h2>
    <ul class="list">
      <li>
        <a class="card item person" href={links.source} rel="noopener">
          <span class="av" aria-hidden="true">
            <img src="/icon-192.png" alt="" loading="lazy" />
          </span>
          <div class="pbody">
            <span class="title">Yorin core team</span>
            <p class="by">yorinapp · GitHub</p>
            <p class="note">The main app, the server and the website</p>
          </div>
        </a>
      </li>
    </ul>
  </section>

  {#each people as g (g.id)}
    <section class="group" aria-labelledby="g-{g.id}">
      <h2 id="g-{g.id}">{g.title}</h2>
      <ul class="list">
        {#each g.list as p (p.id)}
          <li>
            {#if p.url}
              <a class="card item person" href={p.url} rel="noopener">
                <span class="av" aria-hidden="true">
                  <span>{p.name.slice(0, 1).toUpperCase()}</span>
                  {#if p.avatar}<img src={p.avatar} alt="" loading="lazy" referrerpolicy="no-referrer" />{/if}
                </span>
                <div class="pbody">
                  <span class="title">{p.name}</span>
                  <p class="by">{p.handle} · {platformName(p.platform)}</p>
                  {#each p.contributions as c (c.text)}<p class="note">{c.text}</p>{/each}
                </div>
              </a>
            {:else}
              <div class="card item person">
                <span class="av" aria-hidden="true">
                  <span>{p.name.slice(0, 1).toUpperCase()}</span>
                  {#if p.avatar}<img src={p.avatar} alt="" loading="lazy" referrerpolicy="no-referrer" />{/if}
                </span>
                <div class="pbody">
                  <span class="title">{p.name}</span>
                  <p class="by">{p.handle} · {platformName(p.platform)}</p>
                  {#each p.contributions as c (c.text)}<p class="note">{c.text}</p>{/each}
                </div>
              </div>
            {/if}
          </li>
        {/each}
      </ul>
    </section>
  {/each}

  <p class="fine">
    Want to be listed? Send a pull request on <a href={links.source} rel="noopener">GitHub</a>, or an idea on
    <a href={links.discord} rel="noopener">Discord</a> or Reddit.
  </p>
</div>

<style>
  .page {
    padding-top: clamp(32px, 6vw, 64px);
  }
  .head {
    max-width: 720px;
    margin-bottom: var(--space-9);
  }
  .head h1 {
    margin: var(--space-3) 0 var(--space-4);
    font-size: clamp(36px, 5vw, 52px);
    letter-spacing: -0.03em;
    line-height: 1.05;
  }
  .group + .group {
    margin-top: var(--space-9);
  }
  .group h2 {
    font-size: var(--text-title3);
    margin-bottom: var(--space-5);
  }
  .list {
    list-style: none;
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(min(100%, 340px), 1fr));
    gap: var(--space-4);
  }
  .item {
    padding: var(--space-5) var(--space-6);
    display: grid;
    gap: var(--space-1);
    align-content: start;
  }
  .person {
    grid-template-columns: auto 1fr;
    align-items: center;
    gap: var(--space-4);
    height: 100%;
  }
  a.person:hover .title {
    text-decoration: underline;
  }
  .pbody {
    min-width: 0;
    overflow-wrap: anywhere;
  }
  .av {
    position: relative;
    width: 44px;
    height: 44px;
    border-radius: 50%;
    overflow: hidden;
    display: grid;
    place-items: center;
    font-weight: 700;
    color: var(--color-accent-text);
    background: color-mix(in srgb, var(--color-accent-text) 16%, transparent);
  }
  .av img {
    position: absolute;
    inset: 0;
    width: 100%;
    height: 100%;
    object-fit: cover;
  }
  .title {
    font-weight: 600;
    font-size: 17px;
  }
  .by,
  .note {
    color: var(--color-text-2);
    font-size: 14px;
  }
  .note {
    color: var(--color-text-3);
  }
  .fine {
    margin-top: var(--space-9);
    max-width: 720px;
    font-size: 14px;
    color: var(--color-text-3);
  }
  .fine a {
    text-decoration: underline;
  }
</style>
