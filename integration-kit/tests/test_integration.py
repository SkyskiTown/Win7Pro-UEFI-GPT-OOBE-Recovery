"""Tests for the Windows 7 integration overlay. No destructive Windows commands run."""
from pathlib import Path
import re
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]


def read(name):
    return (ROOT / name).read_text(encoding='utf-8-sig')


def test_sources():
    src = read('Create-New-Private-Repo.ps1')
    assert 'SkyskiTown/HDHRProxyWMC-IPTV-Enhanced' in src
    assert 'SkyskiTown/Win7Pro-UEFI-GPT-OOBE-Recovery' in src
    assert "'compat/windows-7'" in src and 'HDHRProxy_SOURCE.txt' in src
    assert '--private' in src and '--push' in src and 'SOURCES.lock' in src
    assert "$hdhrSha -ne $settings['Commit']" in src


def test_staged_payload():
    src = read('build/Prepare-UltraISO.ps1')
    assert "'Windows7'" in src and "'HDHRProxy'" in src
    assert 'AuditStart.cmd' in src and 'Install-HDHRProxy-Win7.ps1' in src
    assert 'C:\\HDHRProxy\\.win7-unified-installed' in src
    assert 'C:\\HDHRProxy\\.win7-core-installed' not in src
    assert 'unified_runtime.py' in src and 'mapping_1959.csv' in src
    assert 'C:\\Win7UltraISO_Additions' in src
    assert '.removeprefix(' in src  # fail if unpatched HDHR source is used
    assert 'AIK.iso' not in src
    assert '$OEM$' in src
    assert 'stop_runtime.py' in src and 'auto_epg.py' in src


def test_win7_powershell2():
    installer = read('integration/Install-HDHRProxy-Win7.ps1')
    for forbidden in (
        'Get-ScheduledTask', 'Register-ScheduledTask', 'New-ScheduledTask',
        'Get-CimInstance', 'Get-NetTCPConnection', 'Get-FileHash',
        'ConvertFrom-Json', 'ForEach-Object -Parallel',
    ):
        assert not re.search(r'(?<!\w)' + re.escape(forbidden) + r'\s*(?!\w)', installer), forbidden
    assert 'schtasks.exe /create' in installer
    assert 'schtasks.exe /query' in installer
    assert 'if (Test-Path $marker)' in installer
    assert 'compileall' in installer
    assert 'ffmpeg.exe' in installer and 'ffprobe.exe' in installer
    assert 'unified_runtime.py' in installer
    assert 'Win32_OperatingSystem' in installer
    assert 'HDHRProxy-Win7-Task.xml' in installer
    assert 'ERROR' not in installer.split("$marker, 'WIN7_HDHRPROXY_UNIFIED_INSTALLED")[0][-150:]  # simple sanity


def test_task_schema():
    src = read('integration/Install-HDHRProxy-Win7.ps1')
    match = re.search(r"\$taskTemplate = @'\s*(<\?xml.*?</Task>)\s*'@", src, re.S)
    assert match, 'Embedded Task Scheduler v2.0 XML not found'
    root = ET.fromstring(match.group(1))
    ns = {'t': 'http://schemas.microsoft.com/windows/2004/02/mit/task'}
    assert root.attrib['version'] == '1.2'
    assert root.find('.//t:LogonTrigger', ns) is not None
    assert root.find('.//t:GroupId', ns).text == 'S-1-5-32-544'
    assert root.find('.//t:RunLevel', ns).text == 'HighestAvailable'
    assert root.find('.//t:MultipleInstancesPolicy', ns).text == 'IgnoreNew'
    assert root.find('.//t:Exec/t:Command', ns).text.endswith('wscript.exe')


def test_post_oobe_guard():
    launcher = read('integration/Launch-HDHRProxy-Win7.vbs')
    assert 'ImageState' in launcher and 'IMAGE_STATE_COMPLETE' in launcher
    assert '.win7-unified-installed' in launcher
    assert 'unified_runtime.py' in launcher
    assert 'main.py' not in launcher
    assert 'pythonw.exe' in launcher


def test_preflight():
    preflight = read('integration/Validate-HDHRProxy-Core-Win7.py')
    compile(preflight, 'Validate-HDHRProxy-Core-Win7.py', 'exec')
    assert 'import auto_epg' in preflight
    assert 'import unified_runtime' in preflight
    assert 'rglob' in preflight and "config.json'" in preflight


def test_docs():
    docs = read('README.md')
    for word in ('Windows 7', 'UltraISO', 'WinPE', 'EPG', 'Python 3.8', '审计'):
        assert word in docs
    assert 'Windows 7' in read('offline-assets/README.md')



def test_canonical_source_pinning():
    cfg=read('HDHRProxy_SOURCE.txt')
    assert 'Repository=SkyskiTown/HDHRProxyWMC-IPTV-Enhanced' in cfg
    assert 'Branch=compat/windows-7' in cfg
    assert re.search(r'Commit=[0-9a-f]{40}',cfg)
    build=read('build/Prepare-UltraISO.ps1')
    assert 'SOURCES.lock' in build and 'HDHRProxy_SOURCE.txt' in build
    assert 'installer\\win7_tasks.ps1' in build
    assert 'win7_job.py' in build


def test_single_win7_dependency_baseline():
    builder = read('build/Prepare-UltraISO.ps1')
    installer = read('integration/Install-HDHRProxy-Win7.ps1')
    version = read('VERSION_REQUIREMENTS.md')
    for name in ('python-3.8.10-amd64.exe', 'ndp48-x86-x64-allos-enu.exe',
                 'epg123Setup_v1.8.4.3.exe', 'ffmpeg.exe', 'ffprobe.exe'):
        assert name in builder, name
        assert name in installer, name
    assert '528040' in installer and '528040' in version
    assert '1.8.4.3' in installer and '1.8.4.3' in version
    assert '7.0.1' in installer and '7.0.1' in version
    assert 'PowerShell 2.0' in installer and 'PowerShell' in version
    assert 'WMF 5.1' not in installer
    assert 'win7_preflight.py' in installer
    assert 'PowerShell 2.0' in read('README.md')
    assert 'PowerShell 2.0' in read('offline-assets/README.md')


if __name__ == '__main__':
    for name, fn in sorted(globals().items()):
        if name.startswith('test_') and callable(fn):
            fn()
            print('PASS', name)
