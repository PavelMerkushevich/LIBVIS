using GLMakie
using Symbolics
using RuntimeGeneratedFunctions
using Observables: throttle

RuntimeGeneratedFunctions.init(@__MODULE__)

# --- Математический движок ---
@variables x y z

function compile_implicit(str)
    try
        parsed = Meta.parse(str)
        # Подготовка выражения для Symbolics
        sym_expr = eval(quote
            let x=$x, y=$y, z=$z
                $parsed
            end
        end)
        if !(sym_expr isa Symbolics.Num)
            sym_expr = Symbolics.Num(sym_expr)
        end
        # Компилируем в быструю функцию f(x, y, z)
        return build_function(sym_expr, x, y, z, expression=Val{false})
    catch e
        @warn "Ошибка в формуле: $str"
        return nothing
    end
end

# --- Интерфейс ---
fig = Figure(size = (1200, 850))
ax = Axis3(fig[1, 1], title = "Визуализатор тел (Задание 6)", 
            perspectiveness = 0.5, aspect = :data)

controls = fig[1, 2] = GridLayout(tellwidth = true, valign = :top)
colsize!(fig.layout, 2, Fixed(300))

Label(controls[1, 1], "Формула F(x,y,z) ≤ 0:", halign = :left, font = :bold)
textbox = Textbox(controls[2, 1], placeholder = "x^2 + y^2 + z^2 - 4", width = 280)
btn_add = Button(controls[3, 1], label = "Добавить ограничивающую поверхность", buttoncolor = :lightgreen)
btn_clr = Button(controls[4, 1], label = "Очистить всё", buttoncolor = :tomato)

Label(controls[5, 1], "\nСписок активных ограничений:", halign = :left)
list_label = Label(controls[6, 1], "Пусто", halign = :left, color = :gray, word_wrap = true)

# --- Состояние ---
res = 60 
constraints = Observable(Function[])
constraint_strs = Observable(String[])

# Область отрисовки (сетка)
box_size = 5.0
xs = range(-box_size, box_size, length=res)
ys = range(-box_size, box_size, length=res)
zs = range(-box_size, box_size, length=res)

# --- Расчет тела ---
# Тело — это пересечение всех полупространств f_i(x,y,z) <= 0
# Математически: MAX(f1, f2, ..., fn) <= 0
# --- Расчет тела ---
body_voxels = lift(constraints) do fs
    data = fill(1.0f0, res, res, res)
    if isempty(fs)
        return data
    end

    # Для циклов нам всё еще нужны полные массивы xs, ys, zs
    for (i, xi) in enumerate(xs), (j, yi) in enumerate(ys), (k, zi) in enumerate(zs)
        val = -Inf32
        for f in fs
            val = max(val, Float32(f(xi, yi, zi)))
        end
        data[i,j,k] = val
    end
    return data
end

# --- Отрисовка ---
# ИСПОЛЬЗУЕМ ТЮПЛЫ (start, stop) ДЛЯ ОСЕЙ
volume!(ax, 
        (xs[1], xs[end]), (ys[1], ys[end]), (zs[1], zs[end]), 
        body_voxels,
        algorithm = :iso, isovalue = 0.0, isorange = 0.05,
        colormap = [:gold, :orange], alpha = 0.9)

# Сетки и декор
tightlimits!(ax)

# --- Логика кнопок ---
on(btn_add.clicks) do _
    str = textbox.stored_string[]
    isnothing(str) && return
    f = compile_implicit(str)
    if !isnothing(f)
        push!(constraints[], f)
        push!(constraint_strs[], str)
        notify(constraints)
        list_label.text = join(constraint_strs[], "\n")
    end
end

on(btn_clr.clicks) do _
    constraints[] = Function[]
    constraint_strs[] = String[]
    notify(constraints)
    list_label.text = "Пусто"
end

display(fig)