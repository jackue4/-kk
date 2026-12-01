"""主城宇宙天空盒（2026-11-26 星球飞行）：复用 _tasks/scene_art/make_sky.py 的接缝 / 两极处理，只换输入输出，星空不再整体虚化（星点要锐）。
输入 raw/space_pano.png（gpt-image-2 出的 2048x1024）→ assets/sky/space_pano.jpg
"""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "scene_art"))
import make_sky as ms
ms.SRC = os.path.join(HERE, "raw", "space_pano.png")
ms.OUT = os.path.join(ms.PROJ, "assets", "sky", "space_pano.jpg")
ms.CHECK = os.path.join(HERE, "check")
_g = ms.gauss
ms.gauss = lambda img, sigma: _g(img, min(sigma, 0.5))
ms.main()
