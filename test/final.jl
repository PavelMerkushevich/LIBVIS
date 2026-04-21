using GLMakie
using Symbolics
using RuntimeGeneratedFunctions
using Observables: throttle

RuntimeGeneratedFunctions.init(@__MODULE__)

# --- Математический движок с защитой от упрощений ---
@variables x y z

function compile_f(str, vars)
    try
        # Заменяем ^ на .^ для векторизации, если нужно, но Symbolics ест обычные
        parsed = Meta.parse(str)
        # Оборачиваем в вычисление внутри контекста переменных
        sym_expr = eval(quote
            let x=$x, y=$y, z=$z
                $parsed
            end
        end)
        # Если результат - просто число (как в случае 0*x), превращаем в символьную константу
        if !(sym_expr isa Symbolics.Num)
            sym_expr = Symbolics.Num(sym_expr)
        end
        return build_function(sym_expr, vars..., expression=Val{false})
    catch e
        @warn "Ошибка в формуле: $str" exception=e
        return nothing
    end
end

# --- Интерфейс ---
fig = Figure(size = (1200, 800), fontsize = 18)
ax = Axis3(fig[1, 1], title = "Улучшенный CSG Визуализатор", 
           perspectiveness = 0.5, aspect = :data)

controls = fig[1, 2] = GridLayout(tellwidth = true, valign = :top)
colsize!(fig.layout, 2, Fixed(280))

Label(controls[1, 1], "Введите формулу:", halign = :left, font = :bold)
textbox = Textbox(controls[2, 1], placeholder = "x^2 + y^2 - 4", width = 250)

btn_surf = Button(controls[3, 1], label = "Добавить Поверхность Z = f(x,y)", buttoncolor = :lightblue)
btn_vol  = Button(controls[4, 1], label = "Добавить Объем F(x,y,z) ≤ 0", buttoncolor = :lightgreen)
btn_mode = Button(controls[5, 1], label = "РЕЖИМ: ПЕРЕСЕЧЕНИЕ (ВЫКЛ)", buttoncolor = :lightgray)
btn_clr  = Button(controls[6, 1], label = "Очистить всё", buttoncolor = :tomato)

# --- Состояние и Динамика ---
res = 55 # Оптимальное разрешение для плавности
surf_funcs = Observable(Function[])
vol_funcs  = Observable(Function[])
show_body  = Observable(false)

# Слежение за камерой для динамического расширения
limits = throttle(0.1, ax.finallimits)

coords = lift(limits) do lim
    # Расширяем сетку под текущий вьюпорт
    x_rng = (lim.origin[1], lim.origin[1] + lim.widths[1])
    y_rng = (lim.origin[2], lim.origin[2] + lim.widths[2])
    z_rng = (lim.origin[3], lim.origin[3] + lim.widths[3])
    
    return (
        range(x_rng[1], x_rng[2], length=res),
        range(y_rng[1], y_rng[2], length=res),
        range(z_rng[1], z_rng[2], length=res),
        x_rng, y_rng, z_rng
    )
end

# --- ЛОГИКА CSG (Пересечение тел) ---
body_voxels = lift(coords, surf_funcs, vol_funcs, show_body) do (xs, ys, zs, _...), s_fs, v_fs, mode
    # Если режим выключен или пусто - возвращаем "пустоту" (значения > 0)
    if !mode || (isempty(s_fs) && isempty(v_fs))
        return fill(1.0f0, res, res, res)
    end

    # Инициализируем массив. В CSG пересечении (AND) мы берем MAX от всех функций уровня.
    # Значение < 0 означает "внутри всех объектов одновременно".
    data = fill(-Inf32, res, res, res) 

    # 1. Обработка неявных объемов F(x,y,z) ≤ 0
    # Это самые простые "резаки" пространства
    if !isempty(v_fs)
        for (i, xi) in enumerate(xs), (j, yi) in enumerate(ys), (k, zi) in enumerate(zs)
            v_val = -Inf32
            for f in v_fs
                v_val = max(v_val, Float32(f(xi, yi, zi)))
            end
            data[i,j,k] = v_val
        end
    end

    # 2. Обработка поверхностей Z = f(x,y)
    if !isempty(s_fs)
        for (i, xi) in enumerate(xs), (j, yi) in enumerate(ys)
            # Считаем все Z-границы в данной точке (x,y)
            z_vals = [Float32(f(xi, yi)) for f in s_fs]
            
            # Если поверхность одна, тело - это всё, что под ней (z ≤ f)
            # Если поверхностей много, тело - это зазор между MIN и MAX
            z_min = minimum(z_vals)
            z_max = maximum(z_vals)

            for (k, zi) in enumerate(zs)
                s_val = (length(s_fs) == 1) ? (zi - z_max) : max(z_min - zi, zi - z_max)
                
                # Объединяем с уже имеющимися объемами (через MAX, т.к. это пересечение)
                if data[i,j,k] == -Inf32
                    data[i,j,k] = s_val
                else
                    data[i,j,k] = max(data[i,j,k], s_val)
                end
            end
        end
    end
    return data
end

# --- Отрисовка ---

# Основное тело (результат пересечения)
volume!(ax, 
    lift(c -> c[4], coords), lift(c -> c[5], coords), lift(c -> c[6], coords), 
    body_voxels,
    algorithm = :iso, isovalue = 0.0, isorange = 0.1,
    colormap = :summer, alpha = 0.8, visible = show_body
)

# Индивидуальные объекты
ind_vis = lift(!, show_body)
plots_cache = []

on(btn_surf.clicks) do _
    f = compile_f(textbox.stored_string[], (x, y))
    isnothing(f) && return
    push!(surf_funcs[], f); notify(surf_funcs)
    
    z_data = lift(c -> [Float32(f(xi, yi)) for xi in c[1], yi in c[2]], coords)
    p = surface!(ax, lift(c->c[1], coords), lift(c->c[2], coords), z_data, 
                 colormap = :Blues, alpha = 0.4, visible = ind_vis)
    push!(plots_cache, p)
end

on(btn_vol.clicks) do _
    f = compile_f(textbox.stored_string[], (x, y, z))
    isnothing(f) && return
    push!(vol_funcs[], f); notify(vol_funcs)
    
    v_data = lift(c -> [Float32(f(xi, yi, zi)) for xi in c[1], yi in c[2], zi in c[3]], coords)
    p = volume!(ax, lift(c->c[4], coords), lift(c->c[5], coords), lift(c->c[6], coords), 
                v_data, algorithm = :iso, isovalue = 0.0, isorange = 0.1,
                colormap = :Reds, alpha = 0.3, visible = ind_vis)
    push!(plots_cache, p)
end

on(btn_mode.clicks) do _
    show_body[] = !show_body[]
    btn_mode.label = show_body[] ? "РЕЖИМ: ТЕЛО (ВКЛ)" : "РЕЖИМ: ТЕЛО (ВЫКЛ)"
    btn_mode.buttoncolor = show_body[] ? :gold : :lightgray
end

on(btn_clr.clicks) do _
    for p in plots_cache; delete!(ax, p); end
    empty!(plots_cache)
    surf_funcs[] = Function[]; vol_funcs[] = Function[]
    show_body[] = false
    notify(surf_funcs); notify(vol_funcs)
end

# Начальный вид
limits!(ax, -4, 4, -4, 4, -4, 4)
display(fig)