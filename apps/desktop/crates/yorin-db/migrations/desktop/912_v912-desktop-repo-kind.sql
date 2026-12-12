-- The kind of a manga repo, `yorin-js` (an extension index) or `aidoku` (a source list), so backups label it right
-- before its index has been read this session. NULL for repos added before this: the backup infers it then.
ALTER TABLE desktop_repo ADD COLUMN kind TEXT;
