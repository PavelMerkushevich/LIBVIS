using GLMakie
using Symbolics
using RuntimeGeneratedFunctions
using Observables: throttle

# Инициализация для генерации быстрых функций
RuntimeGeneratedFunctions.init(@__MODULE__)

# --- Математическое ядро ---
@variables x y z
function compile_f(str)
    try
        # Превращаем строку в Julia-выражение
        parsed = Meta.parse(str)
        # Оборачиваем в контекст Symbolics переменных
        sym_expr = eval(quote let x=$x, y=$y, z=$z; $parsed end end)
        # Гарантируем, что это числовой тип Symbolics
        sym_expr = (sym_expr isa Symbolics.Num) ? sym_expr : Symbolics.Num(sym_expr)
        # Генерируем исполняемую функцию (x, y, z) -> результат
        return build_function(sym_expr, x, y, z, expression=Val{false})
    catch e
        @warn "Ошибка в формуле: $e"
        return nothing
    end
end

# --- Основное приложение ---
function run_app()
    # 1. Окно (используем size вместо deprecated resolution)
    fig = Figure(size = (1200, 800))
    ax = Axis3(fig[1, 1], title = "3D Конструктор тел", 
               perspectiveness = 0.5, aspect = :data)

    # 2. Панель управления (GridLayout)
    controls = fig[1, 2] = GridLayout(tellwidth = true, valign = :top)
    colsize!(fig.layout, 2, Fixed(300))

    # Виджеты
    textbox = Textbox(controls[1, 1], placeholder = "Напр: x^2 + y^2 + z^2 - 16", width = 280)
    btn_add = Button(controls[2, 1], label = "Добавить границу", buttoncolor = :lightblue)
    btn_mode = Button(controls[3, 1], label = "ПОКАЗАТЬ ТЕЛО (ВЫКЛ)", buttoncolor = :lightgray)
    btn_clr = Button(controls[4, 1], label = "Очистить всё", buttoncolor = :tomato)
    Label(controls[5, 1], "Список условий (f(x,y,z) ≤ 0):", halign = :left, font = :bold)
    list_label = Label(controls[6, 1], "", halign = :left, word_wrap = true)

    # --- Состояние ---
    res = 45  # Разрешение воксельной сетки
    funcs = Observable(Function[])
    func_strs = Observable(String[])
    show_body = Observable(false)
    ind_vis = lift(!, show_body) # Индивидуальные поверхности видны только когда тело скрыто
    plots_cache = []

    # Динамическое обновление сетки при зуме (бесконечное увеличение)
    limits_obs = throttle(0.1, ax.finallimits)
    coords = lift(limits_obs) do lim
        x_r = (lim.origin[1], lim.origin[1] + lim.widths[1])
        y_r = (lim.origin[2], lim.origin[2] + lim.widths[2])
        z_r = (lim.origin[3], lim.origin[3] + lim.widths[3])
        return (range(x_r[1], x_r[2], length=res),
                range(y_r[1], y_r[2], length=res),
                range(z_r[1], z_r[2], length=res),
                x_r, y_r, z_r)
    end

    # --- Отрисовка Тела (Пересечение областей) ---
    body_voxels = lift(coords, funcs, show_body) do (xs, ys, zs, _...), fs, mode
        data = fill(1.0f0, res, res, res)
        (!mode || isempty(fs)) && return data
        for (i, xi) in enumerate(xs), (j, yi) in enumerate(ys), (k, zi) in enumerate(zs)
            v = -Inf32
            for f in fs
                # Пересечение в CSG — это максимум от функций f(x,y,z) ≤ 0
                v = max(v, Float32(f(xi, yi, zi)))
            end
            data[i,j,k] = v
        end
        return data
    end

    # Основной объем тела (зеленый)
    volume!(ax, lift(c->c[4], coords), lift(c->c[5], coords), lift(c->c[6], coords),
            body_voxels, algorithm = :iso, isovalue = 0.0, isorange = 0.1,
            colormap = :summer, alpha = 0.8, visible = show_body)

    # --- Логика кнопок ---
    on(btn_add.clicks) do _
        str = textbox.stored_string[]
        (str === nothing || isempty(str)) && return
        f = compile_f(str)
        if !isnothing(f)
            push!(funcs[], f); push!(func_strs[], str)
            notify(funcs); list_label.text = join(func_strs[], "\n")
            
            # Рендер отдельной полупрозрачной поверхности
            v_data = lift(coords) do (xs, ys, zs, _...)
                [Float32(f(xi, yi, zi)) for xi in xs, yi in ys, zi in zs]
            end
            p = volume!(ax, lift(c->c[4], coords), lift(c->c[5], coords), lift(c->c[6], coords),
                        v_data, algorithm = :iso, isovalue = 0.0, isorange = 0.05,
                        alpha = 0.25, visible = ind_vis)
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

    # Установка начального вьюпорта
    limits!(ax, -5, 5, -5, 5, -5, 5)
    return fig
end

# Старт!
fig = run_app()
display(fig)