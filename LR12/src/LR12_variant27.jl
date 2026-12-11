# %% Среда
using Dates, SHA
W = "/user/Котов_Дэвид_Арсенович/LR12"
PY = "/user/.user_venvs/py3.11/bin/python3"
ENGEE_VERSION = "26.11.2-H2"
checks = [
    ("lr12_variant27.py", "af548601e5e8b615c279266611559f418f2d10ff79cde4c55c723bac3c1e612d"),
    ("lab07_lib.py", "d84b83a878f55e95289d76a788dc9fa84d3249d0d33aa719d9db8d6792fd2698"),
    ("lab11_lib.py", "88b6083ffa28bd26ce2c6f4e9c142babae7398eb89185636aaa3207dfe7f396b"),
    ("lab12_lib.py", "917cf8e241f6d565fb730404def628bc694174fd547eccce2fd66046df7158b4"),
    ("demo_gan.py", "f91864ac04208291d274eee14217f5d89291030cbc864eb73b5b0f2467535fe5"),
]
probe = """
import sys, torch, numpy, PIL, lab12_lib
kind, a, b = lab12_lib.variant_settings(27)
print(f'Python {sys.version.split()[0]} | torch {torch.__version__} | NumPy {numpy.__version__} | Pillow {PIL.__version__}')
print(f'{lab12_lib.DEVICE} | потоки PyTorch {torch.get_num_threads()} | набор {kind}')
print('A =', a)
print('B =', b)
"""
cmd = addenv(Cmd(`$PY -c $probe`; dir=W), "LAB_THREADS"=>"1", "CUDA_VISIBLE_DEVICES"=>"")
env_log = joinpath(W, "environment.txt")
open(env_log, "w") do io
    println(io, "UTC ", now(UTC), " | Julia ", VERSION, " | Engee ", ENGEE_VERSION)
    println(io, "Ядер ", Sys.CPU_THREADS, " | ОЗУ, ГиБ ", Sys.total_memory() / 2^30)
    try
        for (f, expected) in checks
            actual = bytes2hex(open(sha256, joinpath(W, f)))
            println(io, f, "  ", actual)
            actual == expected || error("SHA-256 не совпадает. Проверьте файл " * f)
        end
        flush(io)
        run(pipeline(cmd, stdout=io, stderr=io))
        seekend(io)
        println(io, "Проверка среды завершена.")
    catch err
        seekend(io)
        println(io, "Ошибка проверки среды: ", sprint(showerror, err))
        rethrow()
    end
end
read(env_log, String)

# %% Наблюдение за обучением на seed 101
demo = mkpath(joinpath(W, "demo"))
if !all(f -> isfile(joinpath(demo, f)), vcat(["demo12.json", "demo12_fmt.txt"], ["demo12_$(m)_$(n).png" for m in ["A","B"] for n in [100,300,700,1000]]))
    cmd = addenv(Cmd(`$PY -u ../demo_gan.py 12 27`; dir=demo), "LAB_THREADS"=>"1", "CUDA_VISIBLE_DEVICES"=>"")
    run(pipeline(cmd, stdin=devnull, stdout=joinpath(demo,"out_demo.txt"), stderr=joinpath(demo,"err_demo.txt")))
end
read(joinpath(demo, "demo12_fmt.txt"), String)

# %% Основная серия
function series(folder)
    path = mkpath(joinpath(W, folder))
    if !all(f -> isfile(joinpath(path, f)), ["results_v27.json", "A_s101.png", "B_s101.png"])
        cmd = addenv(Cmd(`$PY -u ../lr12_variant27.py`; dir=path), "LAB_THREADS"=>"1", "CUDA_VISIBLE_DEVICES"=>"",
                     "LR12_JULIA"=>string(VERSION), "LR12_ENGEE"=>ENGEE_VERSION)
        run(pipeline(cmd, stdin=devnull, stdout=joinpath(path,"stdout.txt"), stderr=joinpath(path,"stderr.txt")))
    end
    return read(joinpath(path,"stdout.txt"), String)
end
series("main")

# %% Повтор в отдельном процессе
series("repeat")

# %% Образцы seed 101 и упаковка результатов
pack = """
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
import json
folders = [Path(name) for name in ('demo', 'main', 'repeat')]
for folder in folders[1:]:
    result = json.loads((folder/'results_v27.json').read_text(encoding='utf-8'))
    assert result['variant'] == 27 and len(result['per_seed']) == 10
with ZipFile('LR12_results.zip', 'w', ZIP_DEFLATED) as archive:
    archive.write('environment.txt')
    for folder in folders:
        for path in sorted(folder.iterdir()):
            if path.is_file():
                archive.write(path)
print('LR12_results.zip')
"""
zip_status = read(Cmd(`$PY -c $pack`; dir=W), String)
using Images
display(vcat(load(joinpath(W,"main","A_s101.png")), load(joinpath(W,"main","B_s101.png"))))
strip(zip_status)
