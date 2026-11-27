# -*- coding: utf-8 -*-
"""Win7 Python 3.8 preflight: validate full proxy and EPG imports, without starting streams."""
from __future__ import print_function
import json
import os
from pathlib import Path
import sys
import traceback

ROOT = Path(r'C:\HDHRProxy')

def main():
    if sys.version_info[:2] != (3, 8):
        raise RuntimeError('Windows 7 deployment requires Python 3.8')
    if not (ROOT / 'main.py').is_file():
        raise RuntimeError('HDHRProxy source missing')
    sources = list(ROOT.rglob('*.py'))
    if len(sources) < 20:
        raise RuntimeError('Incomplete proxy or EPG Python source files')
    for p in sources:
        with p.open('rb') as stream:
            compile(stream.read(), str(p), 'exec')
    config = json.loads((ROOT / 'config.json').read_text(encoding='utf-8-sig'))
    if not isinstance(config, dict):
        raise RuntimeError('Expected a JSON object in config.json')
    url = config.get('m3u_url') or ''
    file_name = config.get('m3u_file') or ''
    if url:
        if not isinstance(url, str) or not url.strip():
            raise RuntimeError('Invalid subscription URL')
    elif file_name.replace('\\', '/') == 'playlists/channels.m3u':
        if not (ROOT / 'playlists' / 'channels.m3u').is_file():
            raise RuntimeError('No local channels.m3u')
    else:
        raise RuntimeError('Must configure a subscription or local channels.m3u')
    os.chdir(str(ROOT))
    sys.path.insert(0, str(ROOT))
    import main as proxy
    import unified_runtime as runtime
    sys.path.insert(0, str(ROOT / 'epg'))
    import auto_epg as epg_scheduler
    import epg_schedule as schedule
    if not callable(proxy.main) or not callable(runtime.main):
        raise RuntimeError('Proxy / supervisor entry points missing')
    if not callable(epg_scheduler.refresh) or not callable(schedule.action):
        raise RuntimeError('Unified EPG entry points missing')
    print('OK: Windows 7 / Python 3.8 complete proxy + EPG preflight')

if __name__ == '__main__':
    try:
        main()
    except Exception:
        traceback.print_exc()
        sys.exit(1)