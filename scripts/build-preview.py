from pathlib import Path
r=Path(__file__).resolve().parents[1]
s=(r/'index.html').read_text().replace('<link rel="stylesheet" href="diary.css">','<style>'+(r/'diary.css').read_text()+'</style>')
for name in ['friends-data.js','sync-config.js','diary-sync.js']:
 s=s.replace(f'<script src="{name}"></script>','<script>'+(r/name).read_text()+'</script>')
Path('/workspace/2026-friends-real-data-preview.html').write_text(s)
