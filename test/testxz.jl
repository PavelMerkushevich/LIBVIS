using GLMakie
using Symbolics
using RuntimeGeneratedFunctions
using Observables: throttle
using MarchingCubes
using GeometryBasics

RuntimeGeneratedFunctions.init(@__MODULE__)

# --- Математический движок с поддержкой неравенств ---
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
        else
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

# --- Функция для создания сглаженной поверхности через Marching Cubes ---
function create_smooth_surface(f, x_range, y_range, z_range, res=150)
    xs = range(x_range[1], x_range[2], length=res)
    ys = range(y_range[1], y_range[2], length=res)
    zs = range(z_range[1], z_range[2], length=res)
    
    values = [Float32(f(x, y, z)) for x in xs, y in ys, z in zs]
    
    mc = MC(values, Int32; x = xs, y = ys, z = zs)
    march(mc, 0.0f0)
    
    return mc
end

# --- Интерфейс ---
function run_inequality_app()
    fig = Figure(size = (1400, 900), figure_padding = 0)
    
    ax = Axis3(fig[1, 1], 
        title = "Конструктор LIBVIS", 
        perspectiveness = 0.3, 
        aspect = :data,
        alignmode = Outside(-200),
        viewmode = :fit,
        backgroundcolor = :gray95
    )

    controls = fig[1, 2] = GridLayout(tellwidth = true, valign = :top)
    colsize!(fig.layout, 2, Fixed(350))

    textbox = Textbox(controls[1, 1], 
        placeholder = "Напр: x^2 + y^2 + z^2 < 16", 
        width = 330,
        fontsize = 14
    )
    
    btn_add = Button(controls[2, 1], 
        label = " Добавить неравенство", 
        buttoncolor = RGBf(0.4, 0.6, 0.9),
        labelcolor = :white,
        fontsize = 14
    )
    
    # Переключатель режима
    mode_toggle = Toggle(controls[3, 1], active = false)
    mode_label = Label(controls[3, 2], "Режим поверхности", halign = :left)
    
    # Переключатель сглаживания
    smooth_toggle = Toggle(controls[4, 1], active = true)
    smooth_label = Label(controls[4, 2], "Сглаживание", halign = :left)
    
    # Слайдер разрешения
    res_slider = Slider(controls[5, 1], range = 80:10:250, startvalue = 150)
    res_label = Label(controls[5, 2], lift(v -> "Разрешение: $(Int(v))", res_slider.value), halign = :left)
    
    btn_clr = Button(controls[6, 1], 
        label = "Очистить всё", 
        buttoncolor = RGBf(0.9, 0.4, 0.4),
        labelcolor = :white,
        fontsize = 14
    )
    
    Label(controls[7, 1], "Список условий:", halign = :left, font = :bold, fontsize = 14)
    list_label = Label(controls[8, 1], "", 
        halign = :left, 
        word_wrap = true, 
        color = :darkblue,
        fontsize = 12
    )

    # Состояние
    funcs = Observable(Function[])
    func_strs = Observable(String[])
    surface_plots = Observable(Any[])

    # Динамическая сетка
    limits_obs = throttle(0.3, ax.finallimits)
    
    # Функция для обновления поверхностей
    function update_surfaces(fs, lim, res_val, smooth_flag, mode_flag)
        # Очищаем старые поверхности
        for plot in surface_plots[]
            delete!(ax, plot)
        end
        
        if isempty(fs) || !mode_flag
            return []
        end
        
        x_r = (lim.origin[1], lim.origin[1] + lim.widths[1])
        y_r = (lim.origin[2], lim.origin[2] + lim.widths[2])
        z_r = (lim.origin[3], lim.origin[3] + lim.widths[3])
        
        new_plots = []
        colors = [:lightblue, :lightcoral, :lightgreen, :lightsalmon, :lightseagreen, :plum]
        
        for (idx, f) in enumerate(fs)
            try
                if smooth_flag
                    mc = create_smooth_surface(f, x_r, y_r, z_r, Int(res_val))
                    
                    if !isempty(mc.triangles)
                        # Создаем mesh с нормалями
                        vertices = [Point3f(v[1], v[2], v[3]) for v in mc.vertices]
                        triangles = [TriangleFace(t[1], t[2], t[3]) for t in mc.triangles]
                        
                        mesh_obj = GeometryBasics.Mesh(vertices, triangles)
                        
                        p = mesh!(ax, mesh_obj,
                            color = colors[mod1(idx, length(colors))],
                            transparency = true,
                            shading = true,
                            ambient = Vec3f(0.3, 0.3, 0.3)
                        )
                        push!(new_plots, p)
                    end
                else
                    xs = range(x_r[1], x_r[2], length=Int(res_val/2))
                    ys = range(y_r[1], y_r[2], length=Int(res_val/2))
                    zs = range(z_r[1], z_r[2], length=Int(res_val/2))
                    
                    v_data = [Float32(f(x, y, z)) for x in xs, y in ys, z in zs]
                    
                    p = volume!(ax, x_r, y_r, z_r, v_data,
                        algorithm = :iso,
                        isovalue = 0.0,
                        isorange = 0.05,
                        colormap = [:lightblue, :blue],
                        alpha = 0.3,
                        transparency = true
                    )
                    push!(new_plots, p)
                end
            catch e
                @warn "Ошибка при построении поверхности: $e"
            end
        end
        
        return new_plots
    end

    # Наблюдатель для обновления поверхностей
    onany(funcs, limits_obs, res_slider.value, smooth_toggle.active, mode_toggle.active) do fs, lim, res_val, smooth, mode
        surface_plots[] = update_surfaces(fs, lim, res_val, smooth, mode)
    end

    # Обработка кнопок
    on(btn_add.clicks) do _
        str = textbox.stored_string[]
        (str === nothing || isempty(str)) && return
        
        f = compile_inequality(str)
        if !isnothing(f)
            push!(funcs[], f)
            push!(func_strs[], str)
            notify(funcs)
            list_label.text = join(func_strs[], "\n")
        end
    end

    on(btn_clr.clicks) do _
        for plot in surface_plots[]
            delete!(ax, plot)
        end
        empty!(surface_plots[])
        empty!(funcs[])
        empty!(func_strs[])
        notify(funcs)
        list_label.text = ""
        mode_toggle.active = false
    end

    # Добавляем сетку для контекста
    wireframe!(ax, Rect3f(Vec3f(-5, -5, -5), Vec3f(10, 10, 10)), 
        color = :gray40, 
        linewidth = 0.5,
        transparency = true
    )
    
    limits!(ax, -5, 5, -5, 5, -5, 5)
    
    return fig
end

fig = run_inequality_app()
display(fig)