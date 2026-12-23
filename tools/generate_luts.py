"""Regenerate the bundled display previews with colour-science==0.4.7."""
from pathlib import Path
import colour
import numpy as np

PROFILES = {
    'Nikon N-Log · BT.2020': ('NLog', 'ITU-R BT.2020'),
    'Sony S-Log3 · S-Gamut3.Cine': ('SLog3', 'S-Gamut3.Cine'),
    'Sony S-Log3 · S-Gamut3': ('SLog3', 'S-Gamut3'),
    'Sony S-Log2 · S-Gamut': ('SLog2', 'S-Gamut'),
    'Canon C-Log3 · Cinema Gamut': ('CanonLog3', 'Cinema Gamut'),
    'Canon C-Log2 · Cinema Gamut': ('CanonLog2', 'Cinema Gamut'),
    'Canon C-Log3 · BT.2020': ('CanonLog3', 'ITU-R BT.2020'),
    'Panasonic V-Log · V-Gamut': ('VLog', 'V-Gamut'),
    'Fujifilm F-Log · F-Gamut': ('FLog', 'F-Gamut'),
    'Fujifilm F-Log2 · F-Gamut': ('FLog2', 'F-Gamut'),
    'Fujifilm F-Log2 C · F-Gamut C': ('FLog2', 'F-Gamut C'),
    'DJI D-Log · D-Gamut': ('DJIDLog', 'DJI D-Gamut'),
    'Apple Log · BT.2020': ('AppleLogProfile', 'ITU-R BT.2020'),
    'ARRI LogC3 EI800 · AWG3': ('ARRILogC3', 'ARRI Wide Gamut 3'),
    'ARRI LogC4 · AWG4': ('ARRILogC4', 'ARRI Wide Gamut 4'),
    'RED Log3G10 · RWG': ('Log3G10', 'REDWideGamutRGB'),
}

def generate(curve, gamut):
    # 3D .cube ordering, red varies fastest. Normalized camera code values.
    rgb = np.indices((33,)*3)[::-1].reshape(3,-1).T / 32
    linear = getattr(colour.models, 'log_decoding_'+curve)(rgb)
    converted = colour.RGB_to_RGB(linear, gamut, 'ITU-R BT.709')
    # Gentle luminance-preserving shoulder above diffuse highlights.
    peak = np.maximum(converted.max(axis=-1,keepdims=True), .65)
    mapped = converted * (1 - .35*np.exp(-((peak-.65)/.35))) / peak
    output = colour.models.oetf_BT709(np.clip(mapped,0,1))
    assert np.isfinite(output).all()
    return np.rint(output*65535).astype('<u2')

if __name__ == '__main__':
    folder = Path(__file__).resolve().parents[1]/'LUTs'
    folder.mkdir(exist_ok=True)
    for name, profile in PROFILES.items():
        generate(*profile).tofile(folder / (name+'.rgb16'))
