# yorin_aix

Aidoku sources (`.aix` packages) for the Flutter app on iOS. The Swift side is a thin host over the native app's
`AixRuntime` product (`apps/ios/Packages/MangaKit`, WebAssembly on WasmKit): nothing about Aidoku is reimplemented
here.

Channel `yorin/aix`, method `call` with `{method, json}`; the answer is a JSON string, `{"result": …}` or
`{"error": {"code", "message"}}` (the same shape as `yorin/extensions`).

| method | arguments | result |
| --- | --- | --- |
| `fetchList` | `url`, `reload?` | `{url, name, sources: [entry]}` (entries with resolved `packageUrl`, `iconUrl`) |
| `install` | `entry` (list entry JSON), `list` | installed source |
| `uninstall` | `id` | `null` |
| `installed` | | `{installed: [source], broken: [{id, reason}]}` |
| `popular`, `latest` | `source`, `page` | `{mangas, hasNextPage}` |
| `search` | `source`, `page`, `query`, `filters?` | `{mangas, hasNextPage}` |
| `filters` | `source` | `[filter]` (`{type, name, values, state}`, the filter sheet's JSON) |
| `details`, `chapters` | `source`, `manga` | manga / `[chapter]` |
| `pages` | `source`, `chapter` | `[page]` |
| `image` | `source`, `page` | `{path}` (the image, processed, in Caches) |
| `imageRequest` | `source`, `page` | `{url, headers}` |

`source` is the app's source id (`AixSource.appID`, an Int64). The Swift package depends on MangaKit by path; see
`ios/yorin_aix/Package.swift` for why the path is computed from the manifest's real location.
