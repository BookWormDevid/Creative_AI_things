"""ЛР 13, вариант 27. Расчёт с подготовленными пулами Engee."""

import hashlib
import json
import math
import os
import platform
import sys
from datetime import datetime, timezone
from importlib.metadata import version
from pathlib import Path
from time import perf_counter
from unittest.mock import patch
from urllib.parse import urlparse

import numpy as np
import torch
import torch.nn.functional as F
from PIL import Image
from pytorch_fid.inception import FID_WEIGHTS_URL

import lab13_lib as lab

VARIANT = 27
SIZES = (125, 250, 500, 1000, 2000)


def gaussian_control():
    """Две независимые выборки N(0,I). Меньшая серия — префиксы тех же выборок."""
    rng = np.random.default_rng(2026)
    real, generated = rng.standard_normal((2, 2000, 2048))
    fid = {n: lab.frechet(real[:n], generated[:n]) for n in (500, 2000)}
    same = lab.frechet(real, real)
    assert 0 < fid[2000] < fid[500] and abs(same) < 0.01, (fid, same)
    return dict(distribution="N(0,I)", dimension=2048, seed=2026, fid=fid,
                fid_same_sample=same)


def matched_features(pools):
    """Первые 1024 изображения каждой стороны общие для bilinear и nearest."""
    matched = {}
    for name in ("real_train", "base_3000"):
        size = len(pools[f"{name}_nearest"])
        assert size == 1024 and len(pools[f"{name}_bilinear"]) >= size
        matched[f"{name}_bilinear"] = pools[f"{name}_bilinear"][:size]
        matched[f"{name}_nearest"] = pools[f"{name}_nearest"]
    return matched


def measure_variant(pools, base):
    rows = {mode: {} for mode in "AB"}
    measure = lab.measure

    def record(kind, config, seed):
        mode = "A" if config == base else "B"
        result = measure(kind, config, seed)
        rows[mode][seed] = result
        print(mode, seed, result, flush=True)
        return result

    with patch.object(lab, "load_feats", return_value=matched_features(pools)):
        with patch.object(lab, "measure", record):
            summary = lab.variant_summary(VARIANT)
    return rows, summary["rows"]


def fid_curve(pools):
    real = pools["real_train_bilinear"]
    generated = pools["base_3000_bilinear"]
    curve = {}
    for n in SIZES:
        scores = []
        for seed in lab.SEEDS:
            rng = np.random.default_rng(seed)
            a = real[rng.choice(len(real), n, replace=False)].astype(np.float64)
            b = generated[rng.choice(len(generated), n, replace=False)].astype(np.float64)
            scores.append(lab.frechet(a, b))
        curve[n] = dict(scores=scores, mean=float(np.mean(scores)), sd=float(np.std(scores, ddof=1)))
        print("FID от N", n, curve[n], flush=True)
    return curve


def save_samples(kind, output):
    """Те же 32 кадра в обеих ветвях, после предобработки и в размере для просмотра."""
    with np.load(lab.gen_path(kind)) as images:
        indices = np.random.default_rng(101).choice(1024, 32, replace=False)
        x = torch.from_numpy(images["base_3000"][indices]).float() / 255
    for mode, resize in (("A", "bilinear"), ("B", "nearest")):
        kwargs = {"align_corners": False} if resize == "bilinear" else {}
        scaled = F.interpolate(x, size=(299, 299), mode=resize, **kwargs).clamp(0, 1)
        thumbnails = F.interpolate(scaled, size=(64, 64), mode="nearest")
        images = (thumbnails.permute(0, 2, 3, 1).numpy() * 255).round().astype(np.uint8)
        grid = images.reshape(4, 8, 64, 64, 3).transpose(0, 2, 1, 3, 4)
        Image.fromarray(grid.reshape(256, 512, 3)).save(output / f"{mode}_ckpt.png")
    return indices.tolist()


def sha256(path):
    digest = hashlib.sha256()
    with Path(path).open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def inception_revision():
    name = Path(urlparse(FID_WEIGHTS_URL).path).name
    path = Path(torch.hub.get_dir()) / "checkpoints" / name
    return dict(file=name, url=FID_WEIGHTS_URL, sha256=sha256(path), feature_dim=2048)


def run(output):
    kind, a, b = lab.variant_settings(VARIANT)
    assert kind == "two_discs" and lab.DEVICE == "cpu"
    assert {key for key in a if a[key] != b[key]} == {"resize"}
    assert (a["resize"], b["resize"]) == ("bilinear", "nearest")
    assert a["model"] == "base_3000" and a["n"] == a["n_real"] == 1000
    output.mkdir(exist_ok=True)
    start = perf_counter()
    date = datetime.now(timezone.utc).isoformat()
    print("Контроль FID на двух нормальных выборках, 2048 признаков", flush=True)
    control = gaussian_control()
    print("Контроль FID", control, flush=True)
    pools = lab.load_feats(kind)
    per_seed, rows = measure_variant(pools, a)
    summary = [(m, av, sd, bv, delta, ratio if math.isfinite(ratio) else None, flag)
               for m, av, sd, bv, delta, ratio, flag in rows]
    curve = fid_curve(pools)
    samples = save_samples(kind, output)
    names = ["journal_before_run.md", "lr13_variant27.py", "run_v27.sh", "run13.py",
             "lab07_lib.py", "lab11_lib.py", "lab13_lib.py", lab.gen_path(kind), lab.feat_path(kind)]
    report = dict(
        variant=VARIANT, kind=kind, factor="resize_bilinear_to_nearest", config={"A": a, "B": b},
        seeds=list(lab.SEEDS), train_seed=101, paired_pool_size=1024, sample_indices=samples,
        test=control, per_seed=per_seed, summary=summary, curve=curve, date_utc=date,
        wall_seconds=perf_counter() - start, device=lab.DEVICE, python=platform.python_version(),
        packages={name: version(name) for name in ("torch", "torchvision", "pytorch-fid", "numpy", "scipy", "pillow")},
        engee=os.environ.get("LR13_ENGEE", ""), julia=os.environ.get("LR13_JULIA", ""),
        threads=torch.get_num_threads(), blas_threads=int(os.environ.get("OPENBLAS_NUM_THREADS", "2")),
        pools={name: list(features.shape) for name, features in pools.items()},
        inception=inception_revision(), sha256={name: sha256(name) for name in names},
    )
    result = output / "results_v27.json"
    pending = result.with_suffix(".tmp")
    pending.write_text(json.dumps(report, ensure_ascii=False, indent=2, allow_nan=False) + "\n", encoding="utf-8")
    pending.replace(result)
    print("Метрика | A | s(A) | B | Δ | |Δ|/s | >2s", flush=True)
    for row in summary:
        print(*row, sep=" | ", flush=True)


if __name__ == "__main__":
    if len(sys.argv) != 2 or sys.argv[1] not in ("main", "repeat"):
        raise SystemExit("Использование: python lr13_variant27.py main|repeat")
    run(Path(sys.argv[1]))
