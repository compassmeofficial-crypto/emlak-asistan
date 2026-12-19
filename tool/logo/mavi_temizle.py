"""Altın olmayan (mavi baskın) pikselleri şeffaflaştırır: orijinal logodaki mavi ışık huzmesi gider.
Altında R > B olduğu için etkilenmez. logo5_hazirla.py sonunda amblem.png'ye uygulanır."""
import numpy as np
from PIL import Image


def temizle(yol):
    a = np.array(Image.open(yol).convert('RGBA')).astype(np.float32)
    fark = a[..., 2] - a[..., 0]
    a[..., 3] *= np.clip(1 - (fark - 8) / 30, 0, 1)
    Image.fromarray(a.clip(0, 255).astype(np.uint8), 'RGBA').save(yol)
