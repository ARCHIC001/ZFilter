"""Playback-only display LUTs. The original file is never opened for writing."""
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter
from PySide6.QtCore import Qt, QUrl
from PySide6.QtGui import QImage, QPixmap
from PySide6.QtMultimedia import QAudioOutput, QMediaPlayer, QVideoSink
from PySide6.QtWidgets import (QComboBox, QFileDialog, QHBoxLayout, QLabel, QPushButton,
                               QSizePolicy, QSlider, QVBoxLayout, QWidget)
from windows.media import to_qimage


def read_lut(path):
    if path.stat().st_size > 32*1024**2:
        raise ValueError('LUT 文件超过 32 MB')
    n, rows = 0, []
    with path.open(encoding='utf-8-sig') as stream:
        for line in stream:
            fields = line.partition('#')[0].split()
            if not fields or fields[0] in ('TITLE','BMD_TITLE'):
                continue
            if fields[0] in ('LUT_3D_SIZE','3DLUTSIZE') and len(fields)==2 and not n:
                n = int(fields[1])
                if not 2 <= n <= 65:
                    raise ValueError('支持 2–65 阶三维 LUT')
            elif fields[0] in ('DOMAIN_MIN','DOMAIN_MAX','LUT_3D_INPUT_RANGE'):
                bounds = {'DOMAIN_MIN':[0]*3,'DOMAIN_MAX':[1]*3,'LUT_3D_INPUT_RANGE':[0,1]}
                if list(map(float,fields[1:])) != bounds[fields[0]]:
                    raise ValueError('仅支持输入范围 0–1')
            elif len(fields)==3 and len(rows)<n**3:
                rows.append(tuple(map(float,fields)))
            else:
                raise ValueError('三维 .cube 格式错误')
    table = np.asarray(rows,dtype=np.float32).ravel()
    if path.suffix == '.dat' and n and table.size == n**3*3:
        # Resolve DAT varies blue fastest, Pillow varies red fastest.
        table = table.reshape(n,n,n,3).transpose(2,1,0,3).ravel()
    if not n or table.size != n**3*3 or not np.isfinite(table).all():
        raise ValueError('LUT 数据不完整')
    return ImageFilter.Color3DLUT(n, table.tolist())


def poster(path):
    import av
    with av.open(path) as movie:
        frame = next(movie.decode(video=0))
        ratio = min(1,320/max(frame.width,frame.height))
        image = frame.reformat(width=max(1,int(frame.width*ratio)),height=max(1,int(frame.height*ratio)),format='rgb24').to_image()
        return to_qimage(image.rotate(frame.rotation,expand=True))


def timestamp(ms):
    sec = ms//1000
    return f'{sec//60:02}:{sec%60:02}'


class VideoView(QWidget):
    def __init__(self, tasks, report):
        super().__init__()
        self.tasks, self.report = tasks, report
        self.player = QMediaPlayer(self)
        self.audio = QAudioOutput(self)
        self.player.setAudioOutput(self.audio)
        self.sink = QVideoSink(self)
        self.player.setVideoSink(self.sink)
        self.player.errorOccurred.connect(self.failed)
        self.player.mediaStatusChanged.connect(self.loaded)
        self.sink.videoFrameChanged.connect(self.receive)
        self.player.positionChanged.connect(self.position)
        self.player.durationChanged.connect(self.duration)
        self.player.playbackStateChanged.connect(lambda _: self.play.setText('暂停' if self.player.isPlaying() else '播放'))
        self.frame = None
        self.lut = None
        self.generation = self.request = 0
        self.rendering = False
        self.pending = False
        layout = QVBoxLayout(self)
        layout.setContentsMargins(0,0,0,0)
        self.screen = QLabel()
        self.screen.setAlignment(Qt.AlignmentFlag.AlignCenter)
        self.screen.setSizePolicy(QSizePolicy.Policy.Ignored,QSizePolicy.Policy.Ignored)
        layout.addWidget(self.screen,1)
        bar = QHBoxLayout()
        self.play = QPushButton('播放')
        self.play.clicked.connect(self.toggle)
        bar.addWidget(self.play)
        self.slider = QSlider(Qt.Orientation.Horizontal)
        self.slider.sliderMoved.connect(self.player.setPosition)
        self.slider.sliderReleased.connect(lambda: self.player.setPosition(self.slider.value()))
        bar.addWidget(self.slider,1)
        self.time = QLabel()
        bar.addWidget(self.time)
        mute = QPushButton('静音')
        mute.setCheckable(True)
        mute.toggled.connect(self.audio.setMuted)
        bar.addWidget(mute)
        self.profiles = QComboBox()
        self.profiles.setMaximumWidth(208)
        self.profiles.addItem('原片 · 关闭 LUT')
        directory = Path(__file__).resolve().parents[1]/'LUTs'
        for path in sorted([*directory.glob('*.cube'), *directory.glob('*.dat')]):
            self.profiles.addItem(path.stem,str(path))
        self.profiles.currentIndexChanged.connect(self.select_lut)
        bar.addWidget(self.profiles)
        load = QPushButton('导入 LUT')
        load.clicked.connect(self.import_lut)
        bar.addWidget(load)
        layout.addLayout(bar)

    def import_lut(self):
        file, _ = QFileDialog.getOpenFileName(self,'导入预览 LUT','','3D LUT (*.cube *.CUBE)')
        if file:
            self.profiles.addItem(Path(file).stem,file)
            self.profiles.setCurrentIndex(self.profiles.count()-1)

    def select_lut(self,index):
        self.request += 1
        token = self.request
        def ready(lut,error):
            if token != self.request:
                return
            if error:
                self.profiles.setCurrentIndex(0)
                self.report(error)
                return
            self.lut = lut
            self.generation += 1
            self.refresh()
        path = self.profiles.itemData(index)
        if path:
            self.tasks.submit('grade',lambda: read_lut(Path(path)),ready)
        else:
            ready(None,None)

    def load(self,path):
        self.clear()
        self.screen.setText('正在载入视频…')
        self.player.setSource(QUrl.fromLocalFile(path))
        self.player.pause()

    def loaded(self,status):
        if status == QMediaPlayer.MediaStatus.LoadedMedia and not self.player.isPlaying():
            self.player.pause()

    def clear(self):
        self.player.stop()
        self.player.setSource(QUrl())
        self.generation += 1
        self.frame = None
        self.screen.clear()

    def failed(self,code,message):
        if self.player.source().isValid():
            self.screen.setText('无法播放此视频')
            self.report(message)

    def toggle(self):
        if self.player.isPlaying():
            self.player.pause()
        elif self.isVisible():
            self.player.play()

    def position(self,ms):
        if not self.slider.isSliderDown():
            self.slider.setValue(ms)
        self.time.setText(timestamp(ms)+' / '+timestamp(self.player.duration()))

    def duration(self,ms):
        self.slider.setRange(0,ms)
        self.position(self.player.position())

    def receive(self,frame):
        if frame.isValid() and self.player.source().isValid():
            self.frame = frame
            self.refresh()

    def resizeEvent(self,event):
        super().resizeEvent(event)
        self.refresh()

    def refresh(self):
        if self.frame is None:
            return
        if self.rendering:
            self.pending = True
            return
        frame, lut, token = self.frame, self.lut, self.generation
        width, height = max(1,self.screen.width()), max(1,self.screen.height())
        self.rendering = True
        self.pending = False
        def render():
            image = frame.toImage()
            if image.isNull():
                raise ValueError('无法读取视频帧')
            image = image.scaled(width,height,Qt.AspectRatioMode.KeepAspectRatio,Qt.TransformationMode.SmoothTransformation)
            if not lut:
                return image
            image = image.convertToFormat(QImage.Format.Format_RGB888)
            rgb = Image.frombytes('RGB',(image.width(),image.height()),bytes(image.constBits()),'raw','RGB',image.bytesPerLine())
            return to_qimage(rgb.filter(lut))
        def ready(image,error):
            self.rendering = False
            if token == self.generation:
                if error:
                    self.report(error)
                else:
                    self.screen.setPixmap(QPixmap.fromImage(image))
            if self.pending:
                self.refresh()
        self.tasks.submit('grade',render,ready)
