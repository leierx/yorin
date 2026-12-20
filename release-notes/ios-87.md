## Yorin 0.22.27 (87)

CloudStream installs on this iPhone that work the first time.

### Fixed

- **Install on this iPhone:** Run extensions on this iPhone starts the CloudStream engine and waits for it, so the first install works without Try again. A slow install whose answer gets lost is checked instead of shown as an error, and a stopped engine restarts once. You now see a clear message: starting, stopped (with a Restart button) or turned off.
- **Outdated checksums:** CloudStream extensions whose repository lists an outdated checksum install again, instead of failing with "The downloaded file does not match the hash in the repository". Empty or cut-off downloads are still refused. The app downloads the new engine once at launch and keeps your extensions.
