# %% Среда
using Dates, SHA
W = "/user/Котов_Дэвид_Арсенович/LR11"
PY = "/user/.user_venvs/py3.11/bin/python3"
ENGEE_VERSION = "указать версию сеанса"
println("UTC ", now(UTC), " | Julia ", VERSION, " | Engee ", ENGEE_VERSION)
println("Ядер ", Sys.CPU_THREADS, " | ОЗУ, ГиБ ", Sys.total_memory() / 2^30)
for f in ["lab07_lib.py", "lab11_lib.py", "demo_gan.py", "lr11_variant27.py"]
    println(f, "  ", bytes2hex(open(sha256, joinpath(W, f))))
end
run(`$PY -c "import torch, numpy, PIL; print(torch.__version__, numpy.__version__, PIL.__version__)"`)

# %% Наблюдение за обучением на seed 101
demo = mkpath(joinpath(W, "demo"))
if !all(f -> isfile(joinpath(demo, f)), vcat(["demo11.json", "demo11_fmt.txt"], ["demo11_$(m)_$(n).png" for m in ["A","B"] for n in [100,300,700,1500]]))
    cmd = addenv(Cmd(`$PY -u ../demo_gan.py 11 27`; dir=demo), "LAB_THREADS"=>"1", "CUDA_VISIBLE_DEVICES"=>"")
    run(pipeline(cmd, stdin=devnull, stdout=joinpath(demo,"out_demo.txt"), stderr=joinpath(demo,"err_demo.txt")))
end
print(read(joinpath(demo, "demo11_fmt.txt"), String))

# %% Основная серия
if !isfile(joinpath(W, "results_v27.json"))
    cmd = addenv(Cmd(`$PY -u lr11_variant27.py`; dir=W), "LAB_THREADS"=>"1", "CUDA_VISIBLE_DEVICES"=>"",
                 "LR11_JULIA"=>string(VERSION), "LR11_ENGEE"=>ENGEE_VERSION)
    run(pipeline(cmd, stdin=devnull, stdout=joinpath(W,"out_v27.txt"), stderr=joinpath(W,"err_v27.txt")))
end
print(read(joinpath(W, "out_v27.txt"), String))

# %% Листы образцов
using Images
display(vcat(load(joinpath(W,"samples","A_s101.png")), load(joinpath(W,"samples","B_s101.png"))))
