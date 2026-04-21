using GLMakie
using Symbolics
using RuntimeGeneratedFunctions
using Observables: throttle # Важно для производительности

RuntimeGeneratedFunctions.init(@__MODULE__)

# ---------------------------
# Настройка Symbolics
# ---------------------------
@variables x y z

function build_surface_function(expr_str)
    try
        parsed = Meta.parse(expr_str)
        sym_expr = eval(parsed) 
        return build_function(sym_expr, x, y, expression=Val{false})
    catch e
        return nothing
    end
end

# ---------------------------
# Интерфейс и Окна
# ---------------------------
fig = Figure(size = (1000, 800))
ax = Axis3(fig[1, 1], aspect = :data, perspectiveness = 0.5, title = "Динамический зум-режим")

controls = fig[1, 2] = GridLayout(tellwidth = true)
colsize!(fig.layout, 2, Fixed(200))

Label(controls[1, 1], "Введите Z = f(x,y):", halign = :left)
textbox = Textbox(controls[2, 1], placeholder = "x^2 - y^2", width = 180)
btn_add = Button(controls[3, 1], label = "Добавить график", buttoncolor = :lightblue)

# ---------------------------
# Логика динамики
# ---------------------------
res = 70 # Разрешение (не делайте слишком большим для плавности)

# 1. Тормозим обновление лимитов (0.05 сек — оптимально для глаз)
throttled_limits = throttle(0.05, ax.finallimits)

# 2. Создаем Observables для хранения активных функций
active_functions = Observable(Function[])
colors = [:viridis, :plasma, :magma, :inferno]

# 3. Динамические диапазоны, привязанные к камере
xs = lift(throttled_limits) do lim
    range(lim.origin[1], lim.origin[1] + lim.widths[1], length=res)
end

ys = lift(throttled_limits) do lim
    range(lim.origin[2], lim.origin[2] + lim.widths[2], length=res)
end

# ---------------------------
# Отрисовка
# ---------------------------

on(btn_add.clicks) do _
    str = textbox.stored_string[]
    isnothing(str) && return
    
    f = build_surface_function(str)
    if isnothing(f)
        @warn "Ошибка в формуле"
        return
    end

    # Создаем данные для конкретной поверхности, которые зависят от xs и ys
    # lift будет пересчитывать матрицу Z каждый раз, когда меняются xs или ys
    z_data = lift(xs, ys) do x_rng, y_rng
        # Float32 работает быстрее на видеокарте
        [Float32(f(xi, yi)) for xi in x_rng, yi in y_rng]
    end

    # Рисуем поверхность
    color_idx = mod1(length(ax.scene.plots), length(colors))
    surface!(ax, xs, ys, z_data, colormap = colors[color_idx], alpha = 0.8)
end

# Начальные границы
limits!(ax, -5, 5, -5, 5, -5, 5)

display(fig)