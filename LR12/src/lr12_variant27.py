"""Основная серия LR12 в Engee. Запуск из рабочей папки LR12."""
import json
import os
import platform
import time
from datetime import datetime, timezone
from pathlib import Path
from unittest.mock import patch

import numpy as np
import PIL
import torch
from PIL import Image

import lab12_lib as lab


def save_samples(generator, mode):
    images = lab.sample(generator, 32, seed=7).permute(0, 2, 3, 1).numpy()
    rows = [np.concatenate(images[i:i + 8], axis=1) for i in range(0, 32, 8)]
    sheet = Image.fromarray((np.concatenate(rows) * 255).astype("uint8"))

    sheet.resize((1024, 512), Image.Resampling.NEAREST).save(f"{mode}_s101.png")


def main():
    kind, base, changed = lab.variant_settings(27)
    assert kind == "two_discs"
    assert {k for k in base if base[k] != changed[k]} == {"sn"}
    assert base["sn"] is False and changed["sn"] is True
    assert (base["steps"], base["n_train"], base["n_critic"], base["lr_d"]) == (1000, 256, 3, 0.001)
    assert lab.DEVICE == "cpu"
    env = dict(date_utc=datetime.now(timezone.utc).isoformat(), python=platform.python_version(),
               torch=torch.__version__, numpy=np.__version__, pillow=PIL.__version__,
               device=lab.DEVICE, threads=torch.get_num_threads(), cpu_count=os.cpu_count(),
               julia=os.environ["LR12_JULIA"], engee=os.environ["LR12_ENGEE"])
    records = []
    train = lab.run

    def record(scene, config, seed):
        mode = "A" if config == base else "B"
        print(f"Начало {mode}, seed {seed}", flush=True)
        metrics, generator, history = train(scene, config, seed)
        records.append(dict(mode=mode, seed=seed, hist=history, **metrics))
        if seed == 101:
            save_samples(generator, mode)
        print(mode, seed, metrics, flush=True)
        return metrics, generator, history

    start = time.perf_counter()
    with patch.object(lab, "run", record):
        summary = lab.variant_summary(27)
    assert len(records) == 10
    result = dict(**summary, kind=kind, cfg_a=base, cfg_b=changed, per_seed=records,
                  seeds=list(lab.SEEDS), env=env, wall_seconds=time.perf_counter() - start)
    temp = Path("results_v27.tmp")
    temp.write_text(json.dumps(result, ensure_ascii=False), encoding="utf-8")
    temp.replace("results_v27.json")
    for row in summary["rows"]:
        print(*row)


if __name__ == "__main__":
    main()
