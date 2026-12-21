## Yorin 0.22.30 (90)

Extensions on this iPhone install much faster, and CloudStream sources get more time to find links.

### Improved

- **Much faster installs:** extensions on this iPhone are converted with WebAssembly. Big extensions install in about 20 to 30 seconds instead of several minutes, and small ones in a second or two. If it can't be used (for example in Lockdown Mode), Yorin falls back automatically.
- **More time to find links:** CloudStream sources get up to a minute to find links, so all-in-one extensions that check many sites no longer time out. Links found so far show after about 25 seconds, and the full list is ready the next time you open the picker.
- **Streams from your other sources:** titles from CloudStream extensions now find streams from your other sources too (Stremio add-ons, plugins), using the title's IMDb or TMDB id, or a lookup by name and year. Sources that can't be asked are left out instead of showing "Failed".
- **Runtime 8:** the extension runtime updates to 8 and downloads automatically.
