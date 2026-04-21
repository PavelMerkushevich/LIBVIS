using GLMakie

function draw_analytic_intersection()
    fig = Figure(size = (1000, 800))
    ax = Axis3(fig[1, 1], title = "Аналитическое пересечение", perspectiveness = 0.5)

    # 1. Сетки
    x_range = range(-2, 2, length = 100)
    y_range = range(-2, 2, length = 100)
    X = [x for x in x_range, y in y_range]
    Y = [y for x in x_range, y in y_range]

    Z_saddle = X.^2 .- Y.^2
    Z_plane  = X .+ Y

    # 2. Состояния для кнопки
    show_line = Observable(false)
    surf_alpha = Observable(0.7)

    # 3. Поверхности
    s1 = surface!(ax, x_range, y_range, Z_saddle, colormap = :viridis, alpha = surf_alpha)
    s2 = surface!(ax, x_range, y_range, Z_plane, colormap = :plasma, alpha = surf_alpha)

    # 4. Вычисление линий пересечения (аналитически)
    # Уравнение: x^2 - x - (y^2 + y) = 0
    y_vals = range(-2, 2, length = 300)
    line1 = Point3f[]
    line2 = Point3f[]

    for y in y_vals
        a, b, c = 1.0, -1.0, -(y^2 + y)
        d = b^2 - 4a*c
        if d >= 0
            x1 = (-b + sqrt(d)) / 2a
            x2 = (-b - sqrt(d)) / 2a
            push!(line1, Point3f(x1, y, x1^2 - y^2))
            push!(line2, Point3f(x2, y, x2^2 - y^2))
        end
    end

    # Рисуем линии отдельно, чтобы не было паразитных соединений
    # Используем translate!, чтобы поднять их над поверхностью
    l1 = lines!(ax, line1, color = :yellow, linewidth = 5, visible = show_line)
    l2 = lines!(ax, line2, color = :yellow, linewidth = 5, visible = show_line)
    
    translate!(l1, 0, 0, 0.02)
    translate!(l2, 0, 0, 0.02)

    # 5. Кнопка
    btn = Button(fig[2, 1], label = "Показать линию пересечения", tellwidth = false)

    on(btn.clicks) do _
        show_line[] = !show_line[]
        surf_alpha[] = show_line[] ? 0.3 : 0.7
        btn.label = show_line[] ? "Скрыть пересечение" : "Показать пересечение"
    end

    return fig
end

draw_analytic_intersection()