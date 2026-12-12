"""Static tests only. They cannot emulate Windows 7 WinPE, ImageX or BCD."""
from pathlib import Path
from xml.etree import ElementTree as ET

ROOT=Path(__file__).resolve().parents[1]
P=ROOT/'current'/'Payload'
B=ROOT/'current'/'Build'

def ps(name): return (P/name).read_text(encoding='utf-8-sig')
def cmd(path): return path.read_text(encoding='ascii')

def test():
    ns={'a':'urn:schemas-microsoft-com:unattend'}
    xml=ET.parse(P/'Autounattend.xml').getroot()
    ET.parse(P/'OOBE_Unattend.xml')
    assert xml.find('.//a:Reseal/a:Mode',ns).text == 'Audit'
    assert xml.find('.//a:DiskConfiguration',ns) is None
    assert 'PrepareFactoryDisk.cmd' in xml.find('.//a:RunSynchronousCommand/a:Path',ns).text
    disk=cmd(P/'PrepareFactoryDisk.cmd')
    assert disk.index('echo select disk 0') < disk.index('echo clean') < disk.index('echo convert gpt')
    assert disk.index('echo shrink desired=32768') < disk.index('echo create partition primary size=32768')
    build=cmd(B/'00_Prepare_Files_For_UltraISO.cmd')
    verify=cmd(B/'01_Verify_Staging_For_UltraISO.cmd')
    assert '%AIKSRC%\\x64\\StartCD.exe' in build
    assert '%STAGE%\\AIK\\x64\\StartCD.exe' in verify
    assert '%AIKSRC%\\wAIKAMD64.msi' in build
    assert '%STAGE%\\AIK\\wAIKAMD64.msi' in verify
    audit=ps('AuditInitialize.ps1')
    cont=ps('ContinueAfterDrivers.ps1')
    cap=cmd(P/'FactoryCapture.cmd')
    assert 'Win7MergedDisc.tag' in build and 'Win7MergedDisc.tag' in audit
    assert 'Expected 4 pre-created GPT partitions' in audit
    assert 'shrink desired=' not in audit and 'create partition primary' not in audit
    assert 'audit.ready' in audit and 'PrepareFactoryDisk.cmd' in build and 'PrepareFactoryDisk.cmd' in verify
    assert cont.index('/oobe') < cont.index("BCD @('/create'")
    assert '/quit' in cont and 'shutdown.exe /r /t 0' in cont
    assert 'sealed.flag' in cont and "'/device'" in cont
    assert 'install.new.wim' in cap and '/verify' in cap and '/flags "Professional"' in cap
    assert cap.index('reagentc.exe /setosimage') < cap.index('factory-capture-success.txt')
    assert cap.index('factory-capture-success.txt') < cap.index('set id=de94')
    assert cap.index('/delete %CAPTUREID% /cleanup') < cap.index('del /f /q R:\\FactoryTools\\CapturePE.wim') < cap.index('set id=de94')
    assert 'X:\HideFactory.log' in cap and 'X:\VerifyFactory.log' in cap
    assert 'wpeutil reboot' in cap
    assert 'oscdimg' not in build.lower()
    print('PASS: all static guards; hardware validation remains required')

if __name__ == '__main__': test()
