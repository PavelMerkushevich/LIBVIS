using GLMakie
using Symbolics
using RuntimeGeneratedFunctions

RuntimeGeneratedFunctions.init(@__MODULE__)

# --- Движок ---
@variables x y z
function compile_inequality(str)
    try
        s = replace(str, " " => "")
        lhs_str, rhs_str, multiplier = if occursin("<=", s)
            split(s, "<=")[1], split(s, "<=")[2], 1
        elseif occursin(">=", s)
            split(s, ">=")[1], split(s, ">=")[2], -1
        elseif occursin("<", s)
            split(s, "<")[1], split(s, "<")[2], 1
        elseif occursin(">", s)
            split(s, ">")[1], split(s, ">")[2], -1
        else s, "0", 1 end
        expr_str = "(($lhs_str) - ($rhs_str)) * ($multiplier)"
        parsed = Meta.parse(expr_str)
        sym_expr = eval(quote let x=$x, y=$y, z=$z; $parsed end end)
        return build_function(Symbolics.Num(sym_expr), x, y, z, expression=Val{false})
    catch e
        return nothing
    end
end

function run_surface_app()
    fig = Figure(size = (1000, 800))
    ax = Axis3(fig[1, 1], aspect = :data, perspectiveness = 0.3)

    controls = fig[1, 2] = GridLayout(tellwidth = true, valign = :top)
    colsize!(fig.layout, 2, Fixed(250))

    textbox = Textbox(controls[1, 1], placeholder = "z - sin(x) * cos(y)")
    btn_add = Button(controls[2, 1], label = "Отрисовать Surface")
    btn_clr = Button(controls[3, 1], label = "Очистить")

    res = 100
    xs = range(-5, 5, length=res)
    ys = range(-5, 5, length=res)
    
    plots = []

    on(btn_add.clicks) do _
        str = textbox.stored_string[]
        f = compile_inequality(str)
        isnothing(f) && return

        # Для surface! нам нужна матрица Z
        # Мы пытаемся найти Z при которых f(x, y, z) ≈ 0
        # Если выражение простое типа z - x^2, то surface построит идеальный график
        z_vals = [begin
            # Упрощенный поиск корня для демонстрации surface
            # В общем случае для неравенств f(x,y,z) < 0 
            # surface рисует границу раздела
            val = 0.0
            try 
                # Пытаемся вычислить z напрямую, если это функция z(x,y)
                # Если это сложная фигура, surface отрисует один слой
                val = Float32(f(xi, yi, 0.0)) 
            catch; end
            val
        end for xi in xs, yi in ys]

        # --- ВОТ ОН, SURFACE! ---
        p = surface!(ax, xs, ys, z_vals, 
                     colormap = :viridis, 
                     alpha = 0.8, 
                     shading = MultiLightShading)
        
        # Для объема (Volume) внутри этого surface
        # Мы добавляем заполнение под поверхность
        vol_data = [Float32(f(xi, yi, zi)) for xi in xs, yi in ys, zi in range(-5, 5, length=50)]
        v = volume!(ax, (-5, 5), (-5, 5), (-5, 5), vol_data, 
                    algorithm = :iso, isovalue = 0.0, isorange = 0.1,
                    colormap = (:blue, 0.2))

        push!(plots, p, v)
    end

    on(btn_clr.clicks) do _
        for p in plots; delete!(ax, p); end
        empty!(plots)
    end

    return fig
end

display(run_surface_app())