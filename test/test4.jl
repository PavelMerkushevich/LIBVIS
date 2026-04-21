using GLMakie
using Symbolics
using RuntimeGeneratedFunctions
using Observables: throttle

RuntimeGeneratedFunctions.init(@__MODULE__)

# --- Математический движок с поддержкой неравенств ---
@variables x y z
function compile_inequality(str)
    try
        # Заменяем знаки для приведения к стандартному виду f(x,y,z) <= 0
        s = replace(str, " " => "")
        
        lhs_str, rhs_str, multiplier = if occursin("<=", s)
            split(s, "<=")[1], split(s, "<=")[2], 1
        elseif occursin(">=", s)
            split(s, ">=")[1], split(s, ">=")[2], -1
        elseif occursin("<", s)
            split(s, "<")[1], split(s, "<")[2], 1
        elseif occursin(">", s)
            split(s, ">")[1], split(s, ">")[2], -1
        else
            # Если знак не введен, считаем что это f(x,y,z) <= 0
            s, "0", 1
        end

        expr_str = "(($lhs_str) - ($rhs_str)) * ($multiplier)"
        parsed = Meta.parse(expr_str)
        
        sym_expr = eval(quote let x=$x, y=$y, z=$z; $parsed end end)
        sym_expr = (sym_expr isa Symbolics.Num) ? sym_expr : Symbolics.Num(sym_expr)
        
        return build_function(sym_expr, x, y, z, expression=Val{false})
    catch e
        @warn "Ошибка в неравенстве: $e"
        return nothing
    end
end

# --- Интерфейс ---
function run_inequality_app()
    fig = Figure(size = (1200, 800), figure_padding = 0)
    ax = Axis3(fig[1, 1], title = "Конструктор LIBVIS (Contour Mode)", 
               perspectiveness = 0.3, aspect = :data, alignmode = Outside(-200))

    controls = fig[1, 2] = GridLayout(tellwidth = true, valign = :top)
    colsize!(fig.layout, 2, Fixed(320))

    textbox = Textbox(controls[1, 1], placeholder = "Напр: x^2 + y^2 + z^2 < 9", width = 300)
    btn_add = Button(controls[2, 1], label = "Добавить неравенство", buttoncolor = :lightblue)
    btn_mode = Button(controls[3, 1], label = "ПОКАЗАТЬ ТЕЛО (ВЫКЛ)", buttoncolor = :lightgray)
    btn_clr = Button(controls[4, 1], label = "Очистить всё", buttoncolor = :tomato)
    
    Label(controls[5, 1], "Список условий:", halign = :left, font = :bold)
    list_label = Label(controls[6, 1], "", halign = :left, word_wrap = true, color = :darkblue)

    # Состояние
    res = 60 # 60-80 оптимально для contour
    funcs = Observable(Function[])
    func_strs = Observable(String[])
    show_body = Observable(false)
    ind_vis = lift(!, show_body)
    plots_cache = []

    # Динамическая сетка
    limits_obs = throttle(0.5, ax.finallimits)
    coords = lift(limits_obs) do lim
        x_min, x_max = lim.origin[1], lim.origin[1] + lim.widths[1]
        y_min, y_max = lim.origin[2], lim.origin[2] + lim.widths[2]
        z_min, z_max = lim.origin[3], lim.origin[3] + lim.widths[3]
        
        return (
            # Индексы 1-3: Диапазоны для вычислений
            range(x_min, x_max, length=res),
            range(y_min, y_max, length=res),
            range(z_min, z_max, length=res),
            # Индексы 4-6: Кортежи (min, max) для отрисовки Makie
            (x_min, x_max), (y_min, y_max), (z_min, z_max)
        )
    end

    # 1. Логика пересечения ОБЩЕГО ТЕЛА
    body_data = lift(coords, funcs, show_body) do c, fs, mode
        xs, ys, zs = c[1], c[2], c[3]
        data = fill(1.0f0, res, res, res)
        
        # Защита от бага пустого пространства в Makie
        if !mode || isempty(fs)
            data[1, 1, 1] = -1.0f0
            data[end, end, end] = 1.0f0
            return data
        end

        for k in 1:res, j in 1:res, i in 1:res
            v = -100.0f0 # Безопасный минимум вместо -Inf
            for f in fs
                val = Float32(f(xs[i], ys[j], zs[k]))
                if isnan(val) || isinf(val)
                    val = 100.0f0
                end
                v = max(v, clamp(val, -100.0f0, 100.0f0))
            end
            data[i,j,k] = v
        end
        
        # Гарантируем, что диапазон массива всегда пересекает 0.0
        data[1, 1, 1] = min(data[1, 1, 1], -1.0f0)
        data[end, end, end] = max(data[end, end, end], 1.0f0)
        
        return data
    end

    # Отрисовка тела (пересечения)
    contour!(ax, lift(c->c[4], coords), lift(c->c[5], coords), lift(c->c[6], coords),
             body_data, levels = [0.0], color = :gold, alpha = 0.9, 
             colorrange = (-1.0, 1.0), visible = show_body)


    # 2. Обработка добавления отдельных слоев
    on(btn_add.clicks) do _
        str = textbox.stored_string[]
        (str === nothing || isempty(str)) && return
        
        f = compile_inequality(str)
        if !isnothing(f)
            push!(funcs[], f); push!(func_strs[], str)
            notify(funcs); list_label.text = join(func_strs[], "\n")
            
            v_data = lift(coords) do c
                xs, ys, zs = c[1], c[2], c[3]
                data = [Float32(f(xi, yi, zi)) for xi in xs, yi in ys, zi in zs]
                
                # Защита от NaN/Inf для отдельных графиков
                map!(data, data) do val
                    (isnan(val) || isinf(val)) ? 100.0f0 : clamp(val, -100.0f0, 100.0f0)
                end
                # Гарантируем пересечение нуля
                data[1] = min(data[1], -1.0f0)
                data[end] = max(data[end], 1.0f0)
                
                return data
            end

            p = contour!(ax, lift(c->c[4], coords), lift(c->c[5], coords), lift(c->c[6], coords),
                         v_data, levels = [0.0], alpha = 0.2, colormap = :winter, 
                         colorrange = (-1.0, 1.0), visible = ind_vis)
            push!(plots_cache, p)
        end
    end

    # Кнопка переключения режима
    on(btn_mode.clicks) do _
        show_body[] = !show_body[]
        btn_mode.label = show_body[] ? "ПОКАЗАТЬ ТЕЛО (ВКЛ)" : "ПОКАЗАТЬ ТЕЛО (ВЫКЛ)"
        btn_mode.buttoncolor = show_body[] ? :gold : :lightgray
    end

    # Кнопка очистки
    on(btn_clr.clicks) do _
        for p in plots_cache; delete!(ax, p); end
        empty!(plots_cache); empty!(funcs[]); empty!(func_strs[])
        notify(funcs); list_label.text = ""; show_body[] = false
        btn_mode.label = "ПОКАЗАТЬ ТЕЛО (ВЫКЛ)"
        btn_mode.buttoncolor = :lightgray
    end

    limits!(ax, -5, 5, -5, 5, -5, 5)
    return fig
end

fig = run_inequality_app()
display(fig)