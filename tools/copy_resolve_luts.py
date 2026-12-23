"""Copy local DaVinci Resolve tables without resampling or changing their bytes."""
from hashlib import sha256
from pathlib import Path
import shutil

root = Path('/Library/Application Support/Blackmagic Design/DaVinci Resolve/LUT')
app = Path('/Applications/DaVinci Resolve.app/Contents/Resources/LUT')
tables = {
    'Nikon N-Log BT.2020 → 709 BT.1886': 'NIKON3DLUT/N-Log_BT2020_to_REC709_BT1886_size_33.cube',
    'ARRI Alexa LogC → Rec.709': 'Arri/Arri Alexa LogC to Rec709.dat',
    'Panasonic V-Log → V-709': 'Panasonic/V-Log to V-709.cube',
    'Olympus OM-Log400 → BT.709': 'Olympus/Olympus OM-Log400_to_BT.709_v1.0.cube',
    'Samsung Log → Rec.709': 'Samsung/Samsung Log to Rec709.cube',
    'DJI X7 D-Log → Rec.709': 'DJI/DJI_X7_DLOG2Rec709.cube',
    'DJI Phantom 4 D-Log → Rec.709': 'DJI/DJI_Phantom4_DLOG2Rec709.cube',
    'Leica Pure L-Log → Rec.709 γ2.4': 'Leica/Leica Pure L-Log to Rec.709 Gamma 2.4.cube',
}
for look in ['LC-709','LC-709TypeA','Cine+709']:
    tables['Sony S-Log3 SGamut3.Cine → '+look] = 'Sony/SLog3SGamut3.CineTo'+look+'.cube'
for look in ['Gen 5 Film to Video','Gen 5 Film to Extended Video','Pocket 4K Film to Extended Video v4','Pocket 6K Film to Extended Video v4']:
    tables['BMD '+look] = 'Blackmagic Design/Blackmagic '+look+'.cube'
for contrast in ['MEDIUM','LOW']:
    tables['RED RWG Log3G10 → 709 · '+contrast.title()+' R2'] = f'RED/RWG_Log3G10 to REC709_BT1886 with {contrast}_CONTRAST and R_2_Medium size_33 v1.13.cube'

if __name__ == '__main__':
    out = Path(__file__).resolve().parents[1]/'LUTs'
    out.mkdir(exist_ok=True)
    for label, relative in tables.items():
        source = root / relative
        if not source.exists():
            source = app / relative
        dest = out / (label+source.suffix)
        shutil.copyfile(source,dest)
        digest = sha256(source.read_bytes()).hexdigest()
        assert sha256(dest.read_bytes()).hexdigest() == digest
        print(digest,dest.name,source,sep='\t')
