using GLMakie
using Symbolics
using RuntimeGeneratedFunctions
using Observables: throttle

RuntimeGeneratedFunctions.init(@__MODULE__)

# --- Математический движок ---
@variables x y z

function prepare_formula(str)
    # Заменяем 0x на 0*x, чтобы избежать ошибок парсинга шестнадцатеричных чисел
    s = replace(str, r"(\d)x" => s"\1*x")
    s = replace(s, r"(\d)y" => s"\1*y")
    s = replace(s, r"(\d)z" => s"\1*z")
    return s
end

function compile_any_f(str, is_surface=false)
    try
        clean_str = prepare_formula(str)
        expr = eval(Meta.parse(clean_str))
        
        # Превращаем поверхность z = f(x,y) в неявную функцию F(x,y,z) = z - f(x,y)
        if is_surface
            sym_f = z - expr
        else
            sym_f = expr
        end
        
        # ВСЕ функции компилируем от (x, y, z), чтобы не было ошибок в аргументах
        return build_function(sym_f, x, y, z, expression=Val{false})
    catch e
        @warn "Ошибка в формуле" exception=e
        return nothing
    end
end

# --- Интерфейс ---
fig = Figure(size = (1200, 800))
ax = Axis3(fig[1, 1], title = "Строгое пересечение областей (Boolean AND)", perspectiveness = 0.5)

controls = fig[1, 2] = GridLayout(tellwidth = true, valign = :top)
colsize!(fig.layout, 2, Fixed(280))

Label(controls[1, 1], "Формула (пишите 0*x для плоскостей):", halign = :left)
textbox = Textbox(controls[2, 1], placeholder = "x^2 + y^2 + z^2 - 9", width = 250)

btn_surf = Button(controls[3, 1], label = "Добавить как Z = f(x,y)", buttoncolor = :lightblue)
btn_vol  = Button(controls[4, 1], label = "Добавить как F(x,y,z) ≤ 0", buttoncolor = :lightgreen)
btn_mode = Button(controls[5, 1], label = "РЕЖИМ: ОБЩЕЕ ТЕЛО (ВЫКЛ)", buttoncolor = :lightgray)
btn_clr  = Button(controls[6, 1], label = "Очистить всё", buttoncolor = :tomato)

# --- Состояние ---
res = 60 
all_constraints = Observable(Function[]) # Список всех функций F(x,y,z) <= 0
show_body = Observable(false)

limits = throttle(0.1, ax.finallimits)

coords = lift(limits) do lim
    x_r = (lim.origin[1], lim.origin[1] + lim.widths[1])
    y_r = (lim.origin[2], lim.origin[2] + lim.widths[2])
    z_r = (lim.origin[3], lim.origin[3] + lim.widths[3])
    return (range(x_r[1], x_r[2], length=res), 
            range(y_r[1], y_r[2], length=res), 
            range(z_r[1], z_r[2], length=res),
            x_r, y_r, z_r)
end

# --- Логика истинного пересечения ---
body_data = lift(coords, all_constraints, show_body) do (xs, ys, zs, _...), funcs, mode
    if !mode || isempty(funcs)
        return fill(1.0f0, res, res, res)
    end

    # Boolean Intersection: Точка внутри, если ВСЕ F_i(x,y,z) <= 0
    # Это эквивалентно функции F_result = max(F_1, F_2, ..., F_n)
    data = fill(-Inf32, res, res, res)

    for (i, xi) in enumerate(xs), (j, yi) in enumerate(ys), (k, zi) in enumerate(zs)
        current_max = -Inf32
        for f in funcs
            val = Float32(f(xi, yi, zi))
            # Если хоть одна функция дает NaN (например, корень из отрицательного), 
            # считаем, что точка вне области
            if isnan(val)
                current_max = Inf32
                break
            end
            current_max = max(current_max, val)
        end
        data[i, j, k] = current_max
    end
    return data
end

# --- Визуализация ---
volume!(ax, 
    lift(c->c[4], coords), lift(c->c[5], coords), lift(c->c[6], coords), 
    body_data,
    algorithm = :iso, isovalue = 0.0, isorange = 0.05,
    colormap = :viridis, alpha = 0.8, visible = show_body
)

ind_vis = lift(!, show_body)
plots_cache = []

on(btn_surf.clicks) do _
    f = compile_any_f(textbox.stored_string[], true)
    isnothing(f) && return
    push!(all_constraints[], f)
    
    # Для предпросмотра рисуем поверхность
    z_f = eval(Meta.parse(prepare_formula(textbox.stored_string[])))
    f_prev = build_function(z_f, x, y, expression=Val{false})
    
    z_data = lift(c -> [Float32(f_prev(xi, yi)) for xi in c[1], yi in c[2]], coords)
    p = surface!(ax, lift(c->c[1], coords), lift(c->c[2], coords), z_data, 
                 alpha=0.4, colormap=:Blues, visible=ind_vis)
    push!(plots_cache, p)
    notify(all_constraints)
end

on(btn_vol.clicks) do _
    f = compile_any_f(textbox.stored_string[], false)
    isnothing(f) && return
    push!(all_constraints[], f)
    
    v_data = lift(c -> [Float32(f(xi, yi, zi)) for xi in c[1], yi in c[2], zi in c[3]], coords)
    p = volume!(ax, lift(c->c[4], coords), lift(c->c[5], coords), lift(c->c[6], coords), 
                v_data, algorithm=:iso, isovalue=0.0, alpha=0.2, colormap=:Reds, visible=ind_vis)
    push!(plots_cache, p)
    notify(all_constraints)
end

on(btn_mode.clicks) do _
    show_body[] = !show_body[]
    btn_mode.label = show_body[] ? "РЕЖИМ: ОБЩЕЕ ТЕЛО (ВКЛ)" : "РЕЖИМ: ОБЩЕЕ ТЕЛО (ВЫКЛ)"
    btn_mode.buttoncolor = show_body[] ? :gold : :lightgray
end

on(btn_clr.clicks) do _
    for p in plots_cache; delete!(ax, p); end
    empty!(plots_cache)
    all_constraints[] = Function[]
    show_body[] = false
    notify(all_constraints)
end

limits!(ax, -5, 5, -5, 5, -5, 5)
display(fig)