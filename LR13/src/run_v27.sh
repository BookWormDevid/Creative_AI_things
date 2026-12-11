#!/bin/sh
set -eu

PY=$1
export LR13_ENGEE=$2 LR13_JULIA=$3
export LAB_THREADS=3 OPENBLAS_NUM_THREADS=2 OMP_NUM_THREADS=2
export CUDA_VISIBLE_DEVICES=""

stage="Подготовка"
status() {
    printf '%s | %s\n' "$1" "$(date -u '+%Y-%m-%d %H:%M:%S UTC')" > status_v27.tmp
    mv status_v27.tmp status_v27.txt
    cat status_v27.txt
}
trap 'code=$?; if [ "$code" -ne 0 ]; then status "Ошибка. $stage, код $code"; fi' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

if [ ! -f start_v27.txt ]; then
    {
        date -u '+UTC %Y-%m-%d %H:%M:%S'
        printf 'Engee %s | Julia %s\n' "$LR13_ENGEE" "$LR13_JULIA"
        sha256sum journal_before_run.md lr13_variant27.py run13.py run_v27.sh lab07_lib.py lab11_lib.py lab13_lib.py
    } > start_v27.tmp
    mv start_v27.tmp start_v27.txt
fi

stage="Проверка Python"
status "$stage"
"$PY" -c 'import torch, numpy, scipy, PIL; print("torch", torch.__version__)'

stage="Проверка torchvision и pytorch-fid"
status "$stage"
if ! "$PY" -c 'import torch, torchvision; from torchvision.ops import nms; nms(torch.zeros((1, 4)), torch.ones(1), 0.5)' > pip.log 2>&1; then
    torch_version=$("$PY" -c 'import torch; print(torch.__version__.split("+")[0])')
    if [ "$torch_version" != "2.4.1" ]; then
        printf 'Для torch %s требуется совместимая сборка torchvision.\n' "$torch_version" >> pip.log
        exit 1
    fi
    "$PY" -m pip install --disable-pip-version-check --no-deps --force-reinstall \
        'torchvision==0.19.1+cpu' --index-url https://download.pytorch.org/whl/cpu >> pip.log 2>&1
fi
if ! "$PY" -c 'from importlib.metadata import version; assert version("pytorch-fid") == "0.3.0"' >> pip.log 2>&1; then
    "$PY" -m pip install --disable-pip-version-check --no-deps 'pytorch-fid==0.3.0' >> pip.log 2>&1
fi
"$PY" -u - <<'PYTHON' > environment.txt
import os
import sys
from importlib.metadata import version

from pytorch_fid.inception import FID_WEIGHTS_URL
import lab13_lib as lab

print("Engee", os.environ["LR13_ENGEE"], "| Julia", os.environ["LR13_JULIA"])
print("Python", sys.version.split()[0], "|", lab.DEVICE, "| потоки PyTorch", lab.torch.get_num_threads())
for name in ("torch", "torchvision", "pytorch-fid", "numpy", "scipy", "pillow"):
    print(name, version(name))
print("Inception pool3, 2048 |", FID_WEIGHTS_URL)
print("Вариант 27", lab.variant_settings(27))
PYTHON
cat environment.txt

stage="Подготовка пулов, набор 4"
status "$stage"
"$PY" -u run13.py prep 4

for mode in main repeat; do
    stage="Расчёт $mode"
    status "$stage"
    if [ -s "$mode/results_v27.json" ] && [ -s "$mode/A_ckpt.png" ] && [ -s "$mode/B_ckpt.png" ]; then
        printf 'Готовый расчёт %s сохранён.\n' "$mode"
    else
        "$PY" -u lr13_variant27.py "$mode"
    fi
done
status "Готово"
