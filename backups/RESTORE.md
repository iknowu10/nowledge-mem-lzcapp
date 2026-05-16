# Nowledge Mem lzcapp — Restore Procedure

Backup file: `nmem-backup-<DATE>.tar.gz` (per-installation snapshot, not committed to git)
Source on box: `/lzcsys/data/appvar/<package-id>/`
Excluded at backup time: `data-dir/core` (coredump), `data-dir/.cache` (regenerable)

> Replace `<LZC_BOX>` with your lazycat box's SSH host alias and
> `<PKG_ID>` with your package id (see `package.yml`, e.g. `cloud.lazycat.app.nowledge-mem`).
> The container name is derived by stripping the dots from `<PKG_ID>` and
> appending `-nowledge-mem-1` (lzc convention).

## Restore on the box

```bash
ssh <LZC_BOX>

PKG_ID=cloud.lazycat.app.nowledge-mem
CONTAINER="$(echo "$PKG_ID" | tr -d '.')-nowledge-mem-1"

# 1. Make sure the tarball is on the box
ls -lh /tmp/nmem-backup-*.tar.gz
# If missing, push from your workstation:
#   scp ./backups/nmem-backup-*.tar.gz <LZC_BOX>:/tmp/

# 2. Stop the app container (don't restore over a live writer)
lzc-docker stop "$CONTAINER"

# 3. Move current state aside (NOT rm — keep it until restore is verified)
mv "/lzcsys/data/appvar/$PKG_ID" \
   "/lzcsys/data/appvar/$PKG_ID.broken-$(date +%F-%H%M)"

# 4. Extract the backup back into place
cd /lzcsys/data/appvar/
tar -xzf /tmp/nmem-backup-*.tar.gz

# 5. Start the container
lzc-docker start "$CONTAINER"

# 6. Verify health (wait up to ~3 min for first-boot schema work)
lzc-docker ps --filter name="$CONTAINER"
# Expect: "Up ... (healthy)"

lzc-docker exec "$CONTAINER" nmem stats

# 7. Once verified, you can delete the .broken-* dir to reclaim space
```

## What's inside the backup

- `data-dir/.local/share/NowledgeGraph/nowledge_graph_v2.db` — main SQLite DB
- `data-dir/.local/share/NowledgeGraph/nowledge_graph_v2.db.backup.*` — app's own historical backups
- `data-dir/.local/share/NowledgeGraph/search_index/memories_index.lance/` — Lance vector index
- `data-dir/.config/`, `.local/`, `.nowledge-mem/`, `ai-now/` — config, license, agent state
- `_lzc_ext/` — lzc app extension metadata

## Notes

- The backup is per-installation state, not a universal export. Restoring it onto a different box / different package id will not work cleanly.
- Container name pattern: `<pkg-id-no-dots>-nowledge-mem-1` (from your `package.yml`).
- For a portable export, prefer `nmem export <path>` from inside the container.
