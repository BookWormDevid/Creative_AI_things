# %% Среда и фоновый запуск
using Dates
W = "/user/Котов_Дэвид_Арсенович/LR13"
PY = "/user/.user_venvs/py3.11/bin/python3"
ENGEE_VERSION = "26.11.2-H2"
files = ("journal_before_run.md", "lr13_variant27.py", "run_v27.sh", "run13.py",
         "lab07_lib.py", "lab11_lib.py", "lab13_lib.py")
for file in files
    isfile(joinpath(W, file)) || error("Отсутствует " * file)
end
isfile(PY) || error("Интерпретатор Python недоступен: " * PY)
launcher = raw"""
set -eu
cd "$1"
command -v setsid >/dev/null
command -v nohup >/dev/null
command -v flock >/dev/null
setsid nohup flock -n .run.lock sh run_v27.sh "$2" "$3" "$4" >> out_v27.txt 2>> err_v27.txt < /dev/null &
printf 'Запрос на фоновый запуск. PID %s\n' "$!"
"""
message = read(`sh -c $launcher lr13 $W $PY $ENGEE_VERSION $(string(VERSION))`, String)
start_info = "UTC $(now(UTC)) | Julia $VERSION | Engee $ENGEE_VERSION\n"
start_info * message * "Состояние и прогресс — во второй ячейке."

# %% Ход расчёта
W = "/user/Котов_Дэвид_Арсенович/LR13"
function progress13(folder)
    lines = String[]
    for (name, count) in (("status_v27.txt", 1), ("log13_c4.txt", 3), ("out_v27.txt", 8), ("err_v27.txt", 5))
        path = joinpath(folder, name)
        if isfile(path)
            log = readlines(path)
            push!(lines, name * "\n" * join(last(log, min(count, length(log))), "\n"))
        end
    end
    isempty(lines) ? "Журнал пока не создан." : join(lines, "\n\n")
end
progress13(W)

# %% Образцы и архив результатов
using Images
W = "/user/Котов_Дэвид_Арсенович/LR13"
PY = "/user/.user_venvs/py3.11/bin/python3"
pack = """
import json
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

files = [Path(n) for n in ('start_v27.txt', 'status_v27.txt', 'environment.txt',
                          'out_v27.txt', 'err_v27.txt', 'pip.log', 'log13_c4.txt')]
results = []
for folder in ('main', 'repeat'):
    path = Path(folder)
    result = json.loads((path/'results_v27.json').read_text(encoding='utf-8'))
    assert result['variant'] == 27 and result['seeds'] == [101, 102, 103, 104, 105]
    assert all(len(result['per_seed'][mode]) == 5 for mode in 'AB')
    results.append(result)
    files.extend(path/n for n in ('results_v27.json', 'A_ckpt.png', 'B_ckpt.png'))
assert results[0]['sha256'] == results[1]['sha256'], 'Исходники или пулы двух расчётов отличаются.'
tmp = Path('LR13_results.tmp')
with ZipFile(tmp, 'w', ZIP_DEFLATED) as archive:
    for path in files:
        archive.write(path)
tmp.replace('LR13_results.zip')
print('LR13_results.zip')
"""
status_path = joinpath(W, "status_v27.txt")
if isfile(status_path) && startswith(read(status_path, String), "Готово")
    zip_status = read(Cmd(`$PY -c $pack`; dir=W), String)
    display(vcat(load(joinpath(W,"main","A_ckpt.png")), load(joinpath(W,"main","B_ckpt.png"))))
    strip(zip_status)
else
    "Дождись строки «Готово» во второй ячейке."
end
