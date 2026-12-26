"""Install the native debug build on one paired device, without changing SSH access."""
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import sys

ROOT = Path(__file__).resolve().parent.parent
XCODE = '/Applications/Xcode.app/Contents/Developer'

def available(devices):
    result = []
    for device in devices:
        hardware = device.get('hardwareProperties', {})
        connection = device.get('connectionProperties', {})
        product = hardware.get('productType', '') or hardware.get('marketingName', '')
        if hardware.get('reality') == 'simulated' or connection.get('transportType') == 'sameMachine':
            continue
        if not product.startswith(('iPhone','iPad')):
            continue
        if connection.get('pairingState') != 'paired' or device.get('visibilityClass') == 'hidden':
            continue
        # devicectl also returns paired devices that are no longer reachable.
        if connection.get('transportType') != 'wired' and connection.get('tunnelState') != 'connected':
            continue
        if not (hardware.get('udid') and device.get('identifier')):
            continue
        result.append(device)
    return result

def select(devices):
    if not devices:
        raise SystemExit('没有可用真机。用数据线连接 iPhone 或 iPad，解锁并选择「信任」后重试。')
    for idx, device in enumerate(devices,1):
        props = device.get('deviceProperties', {})
        model = device['hardwareProperties'].get('marketingName','iOS')
        print(f"{idx}  {model}  {props.get('name','')}  iOS / iPadOS {props.get('osVersionNumber','')}")
    if len(devices)==1:
        return devices[0]
    answer = input('输入要安装的设备序号，回车取消   ').strip()
    if not answer.isdecimal() or int(answer) not in range(1,len(devices)+1):
        raise SystemExit('已取消。')
    return devices[int(answer)-1]

def main():
    os.chdir(ROOT)
    os.environ.setdefault('DEVELOPER_DIR',XCODE)
    def run(*args, **kwargs):
        subprocess.run(args, check=True, **kwargs)
    with tempfile.TemporaryDirectory(prefix='DeckTerm-install-') as temp:
        inventory = Path(temp)/'devices.json'
        run('xcrun','devicectl','list','devices','--timeout','15','--json-output',
            str(inventory),stdout=subprocess.DEVNULL)
        paired = available(json.loads(inventory.read_text())['result']['devices'])
        if sys.argv[1:]==['--check']:
            print(f'可用的 iPhone 和 iPad 共 {len(paired)} 台。未执行安装。')
            return
        if sys.argv[1:]:
            raise SystemExit('支持 --check 只检查连接。')
        device = select(paired)
        if device.get('deviceProperties',{}).get('developerModeStatus')=='disabled':
            raise SystemExit('请在设备的「设置 → 隐私与安全性 → 开发者模式」中打开，重启后再试。')
        project = ROOT/'DeckTerm.xcodeproj'
        if not re.search(r'DEVELOPMENT_TEAM = [A-Z0-9]+;', (project/'project.pbxproj').read_text()):
            raise SystemExit('首次使用压缩包，请在 Xcode 的 Signing & Capabilities 中为 Debug 选择 Team。')
        build = ROOT/'.build'/'device'
        build.mkdir(parents=True,exist_ok=True)
        udid = device['hardwareProperties']['udid']
        identifier = device['identifier']
        print('正在使用本机 Xcode 签名，已安装的应用会原位更新。',flush=True)
        run('xcodebuild','-quiet','-project',str(project),'-scheme','DeckTerm',
            '-configuration','Debug','-destination','platform=iOS,id='+udid,
            '-derivedDataPath',str(build),'-disableAutomaticPackageResolution',
            '-allowProvisioningUpdates','-allowProvisioningDeviceRegistration','build')
        package = build/'Build/Products/Debug-iphoneos/DeckTerm.app'
        run('xcrun','devicectl','device','install','app','--device',identifier,str(package))
        print('已安装。请打开 DeckTerm。首次使用的设备需要单独授权设备公钥。')

if __name__=='__main__':
    try:
        main()
    except (KeyboardInterrupt, EOFError):
        raise SystemExit('已取消。')
    except subprocess.CalledProcessError as error:
        raise SystemExit(f'安装未完成。请查看上方 Xcode 信息，错误码为 {error.returncode}。')
