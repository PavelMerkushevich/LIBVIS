using GLMakie
using Symbolics
using RuntimeGeneratedFunctions
using Meshing
using GeometryBasics
using Observables: throttle

RuntimeGeneratedFunctions.init(@__MODULE__)

@variables x y z

# --- Движок компиляции ---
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
        else
            s, "0", 1
        end
        expr_str = "(($lhs_str) - ($rhs_str)) * ($multiplier)"
        parsed = Meta.parse(expr_str)
        sym_expr = eval(quote let x=$x, y=$y, z=$z; $parsed end end)
        sym_expr = (sym_expr isa Symbolics.Num) ? sym_expr : Symbolics.Num(sym_expr)
        return build_function(sym_expr, x, y, z, expression=Val{false})
    catch e
        @warn "Ошибка парсинга: $e"
        return nothing
    end
end

# --- Исправленная функция генерации Mesh ---
function generate_mesh_from_data(data, xs, ys, zs)
    algo = MarchingCubes(iso=0.0)
    verts, faces = isosurface(data, algo)
    
    if isempty(verts)
        @info "Поверхность не найдена в данных (0 вершин)."
        return GeometryBasics.Mesh(Point3f[], GLTriangleFace[])
    end

    x_min, x_max = Float32(minimum(xs)), Float32(maximum(xs))
    y_min, y_max = Float32(minimum(ys)), Float32(maximum(ys))
    z_min, z_max = Float32(minimum(zs)), Float32(maximum(zs))
    nx, ny, nz = length(xs), length(ys), length(zs)
    
    real_verts = map(verts) do v
        px = x_min + (v[1] - 1) * (x_max - x_min) / (nx - 1)
        py = y_min + (v[2] - 1) * (y_max - y_min) / (ny - 1)
        pz = z_min + (v[3] - 1) * (z_max - z_min) / (nz - 1)
        return Point3f(px, py, pz)
    end
    
    proper_faces = [GLTriangleFace(f) for f in faces]
    m = GeometryBasics.Mesh(real_verts, proper_faces)
    @info "Mesh создан: $(length(real_verts)) вершин, $(length(proper_faces)) граней."
    return m
end

# --- Основное приложение ---
function run_inequality_app()
    fig = Figure(size = (1200, 800))
    ax = Axis3(fig[1, 1], title = "LIBVIS Mesh Engine", perspectiveness = 0.3, aspect = :data, alignmode = Outside(-200))

    controls = fig[1, 2] = GridLayout(tellwidth = true, valign = :top)
    colsize!(fig.layout, 2, Fixed(300))

    textbox = Textbox(controls[1, 1], placeholder = "x^2 + y^2 + z^2 < 9")
    btn_add = Button(controls[2, 1], label = "Добавить неравенство", buttoncolor = :lightblue)
    btn_mode = Button(controls[3, 1], label = "ОБЩЕЕ ТЕЛО (ВЫКЛ)", buttoncolor = :lightgray)
    btn_clr = Button(controls[4, 1], label = "Очистить всё", buttoncolor = :tomato)
    list_label = Label(controls[5, 1], "", halign = :left, word_wrap = true)

    # Настройки сетки
    res = 120 
    xr = range(-5.0f0, 5.0f0, length=res)
    yr = range(-5.0f0, 5.0f0, length=res)
    zr = range(-5.0f0, 5.0f0, length=res)

    funcs = Observable(Function[])
    func_strs = Observable(String[])
    show_body = Observable(false)
    ind_vis = lift(!, show_body)
    plots_cache = []

    # Логика общего тела (Пересечение)
    body_mesh = lift(funcs, show_body) do fs, mode
        if !mode || isempty(fs)
            return GeometryBasics.Mesh(Point3f[], GLTriangleFace[])
        end
        # Для пересечения: регион, где ВСЕ f(x,y,z) <= 0. 
        # Граница — это f_max = 0.
        data = [Float32(maximum(f(xi, yi, zi) for f in fs)) for xi in xr, yi in yr, zi in zr]
        return generate_mesh_from_data(data, xr, yr, zr)
    end

    mesh!(ax, body_mesh, color = :gold, shading = true, visible = show_body)

    # Кнопка добавления
    on(btn_add.clicks) do _
        str = textbox.stored_string[]
        (isnothing(str) || isempty(str)) && return
        
        f = compile_inequality(str)
        if !isnothing(f)
            push!(funcs[], f)
            push!(func_strs[], str)
            notify(funcs)
            list_label.text = join(func_strs[], "\n")
            
            data = [Float32(f(xi, yi, zi)) for xi in xr, yi in yr, zi in zr]
            m = generate_mesh_from_data(data, xr, yr, zr)
            
            p = mesh!(ax, m, color = (:cyan, 0.4), transparency = true, 
                      shading = true, visible = ind_vis)
            push!(plots_cache, p)
            
            # Сбрасываем камеру, чтобы объект попал в кадр
            autolimits!(ax)
        end
    end

    on(btn_mode.clicks) do _
        show_body[] = !show_body[]
        btn_mode.label = show_body[] ? "ОБЩЕЕ ТЕЛО (ВКЛ)" : "ОБЩЕЕ ТЕЛО (ВЫКЛ)"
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