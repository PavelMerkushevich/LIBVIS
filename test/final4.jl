using GLMakie
using Symbolics
using RuntimeGeneratedFunctions
using Observables: throttle

RuntimeGeneratedFunctions.init(@__MODULE__)

# --- Умный парсер неравенств ---
@variables x y z

function parse_inequality(str)
    str = replace(str, " " => "") # Чистим пробелы
    try
        # Определяем оператор и части выражения
        op = nothing
        lhs_str, rhs_str = "", "0"
        
        for check_op in [">=", "<=", ">", "<", "="]
            if occursin(check_op, str)
                op = check_op
                parts = split(str, check_op)
                lhs_str, rhs_str = parts[1], parts[2]
                break
            end
        end

        lhs = eval(quote let x=$x, y=$y, z=$z; $(Meta.parse(lhs_str)) end end)
        rhs = eval(quote let x=$x, y=$y, z=$z; $(Meta.parse(rhs_str)) end end)
        
        # Превращаем всё в вид F(x,y,z) <= 0
        final_expr = if op == "<" || op == "<=" || op == "="
            lhs - rhs
        elseif op == ">" || op == ">="
            rhs - lhs
        else
            lhs # Если оператора нет, считаем что это f(x,y,z) <= 0
        end

        return build_function(Symbolics.Num(final_expr), x, y, z, expression=Val{false})
    catch e
        @warn "Ошибка в формуле: $str"
        return nothing
    end
end

# --- Интерфейс ---
fig = Figure(size = (1200, 850), fontsize = 16)
ax = Axis3(fig[1, 1], title = "CSG Конструктор (Неравенства)", 
            perspectiveness = 0.5, aspect = :data)

controls = fig[1, 2] = GridLayout(tellwidth = true, valign = :top)
colsize!(fig.layout, 2, Fixed(320))

textbox = Textbox(controls[1, 1], placeholder = "Пример: x^2 + y^2 < 2z", width = 300)
btn_add = Button(controls[2, 1], label = "Добавить ограничение", buttoncolor = :lightblue)
btn_mode = Button(controls[3, 1], label = "РЕЖИМ: ГРАНИЦЫ (ВКЛ)", buttoncolor = :lightgray)
btn_clr = Button(controls[4, 1], label = "Очистить всё", buttoncolor = :tomato)

Label(controls[5, 1], "Текущая система:", halign = :left, font = :bold)
list_label = Label(controls[6, 1], "Ожидание ввода...", halign = :left, word_wrap = true, color = :darkblue)

# --- Состояние ---
res = 85 # Повышенное разрешение для гладкости
funcs = Observable(Function[])
func_strs = Observable(String[])
show_body = Observable(false)
ind_vis = lift(!, show_body)

limits = throttle(0.05, ax.finallimits)
coords = lift(limits) do lim
    x_r = (lim.origin[1], lim.origin[1] + lim.widths[1])
    y_r = (lim.origin[2], lim.origin[2] + lim.widths[2])
    z_r = (lim.origin[3], lim.origin[3] + lim.widths[3])
    return (range(x_r[1], x_r[2], length=res), range(y_r[1], y_r[2], length=res), 
            range(z_r[1], z_r[2], length=res), x_r, y_r, z_r)
end

# --- Расчет тела (Пересечение) ---
body_voxels = lift(coords, funcs, show_body) do (xs, ys, zs, _...), fs, mode
    data = fill(1.0f0, res, res, res)
    (!mode || isempty(fs)) && return data
    
    for (i, xi) in enumerate(xs), (j, yi) in enumerate(ys), (k, zi) in enumerate(zs)
        v = -Inf32
        for f in fs
            # Пересечение = МАКСИМУМ из функций уровня
            v = max(v, Float32(f(xi, yi, zi)))
        end
        data[i,j,k] = v
    end
    return data
end

# Отрисовка Тела (Гладкая)
volume!(ax, lift(c->c[4], coords), lift(c->c[5], coords), lift(c->c[6], coords),
        body_voxels, algorithm = :iso, isovalue = 0.0, isorange = 0.02, # Маленький isorange убирает сетку
        colormap = :viridis, alpha = 0.9, visible = show_body)

# --- Отдельные поверхности ---
plots_cache = []

on(btn_add.clicks) do _
    str = textbox.stored_string[]
    f = parse_inequality(str)
    isnothing(f) && return
    
    push!(funcs[], f); push!(func_strs[], str)
    notify(funcs)
    list_label.text = join(func_strs[], "\n")
    
    v_data = lift(coords) do (xs, ys, zs, _...)
        [Float32(f(xi, yi, zi)) for xi in xs, yi in ys, zi in zs]
    end
    
    # Отрисовка тонкой границы
    p = volume!(ax, lift(c->c[4], coords), lift(c->c[5], coords), lift(c->c[6], coords),
                v_data, algorithm = :iso, isovalue = 0.0, isorange = 0.05,
                alpha = 0.3, visible = ind_vis)
    push!(plots_cache, p)
end

on(btn_mode.clicks) do _
    show_body[] = !show_body[]
    btn_mode.label = show_body[] ? "РЕЖИМ: ТЕЛО (ВКЛ)" : "РЕЖИМ: ГРАНИЦЫ (ВКЛ)"
    btn_mode.buttoncolor = show_body[] ? :gold : :lightgray
end

on(btn_clr.clicks) do _
    for p in plots_cache; delete!(ax, p); end
    empty!(plots_cache); empty!(funcs[]); empty!(func_strs[])
    notify(funcs); list_label.text = "Ожидание..."; show_body[] = false
end

limits!(ax, -4, 4, -4, 4, -4, 4)
display(fig)