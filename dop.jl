using WebGLMakie
using Symbolics
using RuntimeGeneratedFunctions
using Observables: throttle

RuntimeGeneratedFunctions.init(@__MODULE__)

# --- Математический движок с поддержкой неравенств ---
@variables x y z
function compile_inequality(str)
    try
        # Заменяем знаки для приведения к стандартному виду f(x,y,z) <= 0
        # f > g  => g - f <= 0
        # f < g  => f - g <= 0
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
    ax = Axis3(fig[1, 1], title = "Конструктор LIBVIS", perspectiveness = 0.3, aspect = :data,alignmode = Outside(-200))

    controls = fig[1, 2] = GridLayout(tellwidth = true, valign = :top)
    colsize!(fig.layout, 2, Fixed(320))

    textbox = Textbox(controls[1, 1], placeholder = "Напр: x^2 + y^2 < 4", width = 300)
    btn_add = Button(controls[2, 1], label = "Добавить неравенство", buttoncolor = :lightblue)
    btn_mode = Button(controls[3, 1], label = "ПОКАЗАТЬ ТЕЛО (ВЫКЛ)", buttoncolor = :lightgray)
    btn_clr = Button(controls[4, 1], label = "Очистить всё", buttoncolor = :tomato)
    
    Label(controls[5, 1], "Список условий:", halign = :left, font = :bold)
    list_label = Label(controls[6, 1], "", halign = :left, word_wrap = true, color = :darkblue)

    # Состояние
    res = 120 
    funcs = Observable(Function[])
    func_strs = Observable(String[])
    show_body = Observable(false)
    ind_vis = lift(!, show_body)
    plots_cache = []

    # Динамическая сетка
    limits_obs = throttle(1, ax.finallimits)
    coords = lift(limits_obs) do lim
        x_r = (lim.origin[1], lim.origin[1] + lim.widths[1])
        y_r = (lim.origin[2], lim.origin[2] + lim.widths[2])
        z_r = (lim.origin[3], lim.origin[3] + lim.widths[3])
        return (range(x_r[1], x_r[2], length=res),
                range(y_r[1], y_r[2], length=res),
                range(z_r[1], z_r[2], length=res),
                x_r, y_r, z_r)
    
    end

    # Логика пересечения
    body_voxels = lift(coords, funcs, show_body) do (xs, ys, zs, _...), fs, mode
        data = fill(1.0f0, res, res, res)
        (!mode || isempty(fs)) && return data
        for (i, xi) in enumerate(xs), (j, yi) in enumerate(ys), (k, zi) in enumerate(zs)
            v = -Inf32
            for f in fs
                v = max(v, Float32(f(xi, yi, zi)))
            end
            data[i,j,k] = v
        end
        return data
    end

    volume!(ax, lift(c->c[4], coords), lift(c->c[5], coords), lift(c->c[6], coords),
            body_voxels, algorithm = :iso, isovalue = 0.0, isorange = 0.3,
            colormap = :winter, alpha = 1, visible = show_body)
    

    # Обработка кнопок
    on(btn_add.clicks) do _
        str = textbox.stored_string[]
        (str === nothing || isempty(str)) && return
        
        f = compile_inequality(str)
        if !isnothing(f)
            push!(funcs[], f); push!(func_strs[], str)
            notify(funcs); list_label.text = join(func_strs[], "\n")
            
            v_data = lift(coords) do (xs, ys, zs, _...)
                [Float32(f(xi, yi, zi)) for xi in xs, yi in ys, zi in zs]
            end
            p = volume!(ax, lift(c->c[4], coords), lift(c->c[5], coords), lift(c->c[6], coords),
                        v_data, algorithm = :iso, isovalue = 0.0, isorange = 0.2,
                        alpha = 0.2, visible = ind_vis)
            push!(plots_cache, p)
        end
    end

    on(btn_mode.clicks) do _
        show_body[] = !show_body[]
        btn_mode.label = show_body[] ? "ПОКАЗАТЬ ТЕЛО (ВКЛ)" : "ПОКАЗАТЬ ТЕЛО (ВЫКЛ)"
        btn_mode.buttoncolor = show_body[] ? :gold : :lightgray
    end

    on(btn_clr.clicks) do _
        for p in plots_cache; delete!(ax, p); end
        empty!(plots_cache); empty!(funcs[]); empty!(func_strs[])
        notify(funcs); list_label.text = ""; show_body[] = false
    end

    limits!(ax, -5, 5, -5, 5, -5, 5)
    return fig
end

fig = run_inequality_app()
display(fig)