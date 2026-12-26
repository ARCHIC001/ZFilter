"""No external dependencies or camera files required."""
import struct
import sys
from datetime import datetime, timedelta
from pathlib import Path
from tempfile import TemporaryDirectory
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
import nikonfilter as core
from filter_bridge import scan


def exif(seconds):
    stamp = datetime(2025,12,31,23,59,40)+timedelta(seconds=seconds)
    date = stamp.strftime('%Y:%m:%d %H:%M:%S').encode()+b'\0'
    return (b'II*\0'+struct.pack('<IH',8,1)+struct.pack('<HHIII',0x8769,4,1,26,0)
            +struct.pack('<H',1)+struct.pack('<HHIII',0x9003,2,20,44,0)+date)


def test_timelapse():
    with TemporaryDirectory() as tmp:
        base = Path(tmp).resolve()
        root = base/'Trip'
        card = root/'DCIM'/'100'
        card.mkdir(parents=True)
        existing = base/'TripLRT001'
        existing.mkdir()
        for i,t in enumerate([*range(0,80,5),*range(300,450,10),777]):
            data = exif(t)
            (card/f'S{i}.NEF').write_bytes(data)
            (card/f'S{i}.JPG').write_bytes(b'\xff\xd8\xff\xe1'+struct.pack('>H',len(data)+8)+b'Exif\0\0'+data)
        (card/'S2.xmp').write_bytes(b'edit')
        for i in range(30):
            (card/f'Burst{i}.NEF').write_bytes(exif(900+i//5))
        (card/'unknown.NEF').write_bytes(b'bad')
        before = {p:p.read_bytes() for p in card.iterdir()}
        assert not core.preview_scan(root,{'1','2'})['lrt_sequences']
        pre = scan(root,travel=True,timelapse=True)['preview']
        assert (pre['lrt_sequences'],pre['lrt_frames'],pre['lrt_files'])==(2,31,63),pre
        assert pre['travel_jpg_dated']==1
        assert core.preview_scan(root,{'1'},False,True)['lrt_files']==31
        for dry in (True,False):
            stats,preview,log = core.organize_folder(root,'normal',set(),dry,False,True,timelapse=True)
            assert stats.moved==len(before) and not stats.errors and pre==preview
            if dry:
                assert not log and not (base/'TripLRT002').exists()
        assert not list(existing.iterdir())
        assert len(list((base/'TripLRT002').iterdir()))==33
        assert len(list((base/'TripLRT003').iterdir()))==30
        assert scan(root,timelapse=True)['preview']['lrt_frames']==0
        assert core.undo_last_execution(root,False).reverted==len(before)
        assert all(p.read_bytes()==data for p,data in before.items())
        assert sorted(base.glob('*LRT*'))==[existing]
        core.organize_folder(root,'normal',set(),verbose=False)
        assert scan(root,timelapse=True)['preview']['lrt_frames']==31
        print('PASS paired, midnight, bursts, multiple runs, sidecar, travel, custom, dry run, collision, undo, re-scan')


if __name__=='__main__':
    test_timelapse()
