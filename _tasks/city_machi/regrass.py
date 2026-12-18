"""把 cl_ground.webp 的草地那一格调成和樱丘街区同一种草（偏黄、没那么荧光）。只乘色比、别的格不动；按目标均色算，重复跑不会越调越偏。"""
import cv2, numpy as np
P = "content/map_shibuya/textures/cl_ground.webp"; T = np.array([136, 172, 90.])[::-1]
a = cv2.imdecode(np.fromfile(P, np.uint8), 1); S = a.shape[0] // 2; g = a[S:, :S].astype(np.float32); k = T / g.reshape(-1, 3).mean(0); print("色比 BGR", k)
if np.abs(k - 1).max() > .01:
    w = np.clip((g.min(2, keepdims=True) - 150) / 60, 0, 1); a[S:, :S] = np.clip(g * (k * (1 - w) + w), 0, 255).round().astype(np.uint8)      # 小白花不染色
    cv2.imencode(".webp", a, [cv2.IMWRITE_WEBP_QUALITY, 92])[1].tofile(P)
