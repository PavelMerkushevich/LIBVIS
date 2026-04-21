using GLMakie
using Makie
using ForwardDiff
using LinearAlgebra
import Base: +

struct SurfaceIntersectionApp
    fig::Figure
    input_field::Textbox
    add_button::Button
    compute_intersections_button::Button
    clear_button::Button
    surface_labels::Vector{Label}
    ax::Axis3
    surfaces::Vector{Function}
    surface_colors::Vector{Symbol}
    current_intersections::Vector{Any}
    surface_plots::Vector{Any}
    status_label::Label
end

function SurfaceIntersectionApp()
    fig = Figure(size = (1400, 900), backgroundcolor = :white)
    
    # Создаем заголовок
    Label(fig[1, 1:4], "3D Surface Intersection Visualizer", 
          fontsize = 24, font = :bold, color = :navy)
    
    # Создаем элементы интерфейса с правильными атрибутами
    input_field = Textbox(fig[2, 1], 
                          width = 400,
                          placeholder = "f(x,y,z)=0 (например: x^2+y^2+z^2-4)",
                          textcolor = :black,
                          textcolor_placeholder = :gray,
                          boxcolor = :white,
                          bordercolor = :gray)
    
    add_button = Button(fig[2, 2], label = "Добавить")
    compute_intersections_button = Button(fig[2, 3], label = "Пересечения")
    clear_button = Button(fig[2, 4], label = "Очистить")
    
    # Панель с информацией о поверхностях - используем правильные атрибуты для Box
    box_layout = GridLayout(fig[3:5, 1])
    
    # Создаем рамку вокруг списка поверхностей
    box = Box(box_layout[1:9, 1],
              color = (:grey, 0.1),
              strokecolor = :black,
              strokewidth = 1)
    
    Label(box_layout[1, 1], "Добавленные поверхности:", 
          fontsize = 16, font = :bold, 
          padding = (10, 10, 5, 5))
    
    # Список поверхностей
    surface_labels = Label[]
    for i in 1:8
        label = Label(box_layout[i+1, 1], "─", 
                     fontsize = 14, color = :gray,
                     padding = (20, 10, 2, 2))
        push!(surface_labels, label)
    end
    
    # Статус бар
    status_label = Label(fig[6, 1:4], "Готов к работе. Введите уравнение поверхности.", 
                        fontsize = 14, 
                        color = :darkgreen, 
                        #backgroundcolor = (:lightgreen, 0.3),
                        padding = (10, 10, 5, 5),
                        width = 1200,
                        height = 30)
    
    # 3D оси для визуализации
    ax = Axis3(fig[3:5, 2:4], 
               title = "3D Визуализация поверхностей и их пересечений",
               xlabel = "X", ylabel = "Y", zlabel = "Z",
               limits = (-3, 3, -3, 3, -3, 3),
               backgroundcolor = :white,
               #gridcolor = :lightgray
               )
    
    # Данные приложения
    surfaces = Function[]
    surface_colors = [:red, :blue, :green, :orange, :purple, :brown, :pink, :yellow]
    current_intersections = []
    surface_plots = []
    
    app = SurfaceIntersectionApp(fig, input_field, add_button, 
                                 compute_intersections_button, clear_button,
                                 surface_labels, ax, surfaces, surface_colors, 
                                 current_intersections, surface_plots, status_label)
    
    # Настраиваем обработчики событий
    on(add_button.clicks) do clicks
        add_surface!(app)
    end
    
    on(compute_intersections_button.clicks) do clicks
        compute_and_plot_intersections!(app)
    end
    
    on(clear_button.clicks) do clicks
        clear_all!(app)
    end
    
    return app
end

function parse_equation(expr_str::String)
    try
        # Очищаем строку
        expr_str = strip(expr_str)
        
        # Заменяем ^ на ** для Julia
        expr_str = replace(expr_str, "^" => "^")
        
        # Используем безопасный парсинг
        expr = Meta.parse(expr_str)
        
        # Создаем функцию, которая принимает x, y, z
        f = (x, y, z) -> eval(Expr(:call, expr, :x, :y, :z))
        
        return f
    catch e
        error("Неверный формат уравнения: $e")
    end
end

function add_surface!(app)
    if !isnothing(app.input_field.stored_string[]) && !isempty(app.input_field.stored_string[])
        try
            # Получаем строку из поля ввода
            equation_str = app.input_field.stored_string[]
            
            # Парсим уравнение
            f = parse_equation(equation_str)
            
            # Добавляем поверхность в список
            push!(app.surfaces, f)
            
            # Визуализируем поверхность
            idx = length(app.surfaces)
            color = app.surface_colors[mod1(idx, end)]
            plot_surface!(app, f, color, idx)
            
            # Обновляем список поверхностей в UI
            for (i, label) in enumerate(app.surface_labels)
                if i <= length(app.surfaces)
                    # Обрезаем длинные уравнения для отображения
                    short_eq = length(equation_str) > 30 ? equation_str[1:27]*"..." : equation_str
                    label.text = "S$i: $short_eq"
                    label.color = app.surface_colors[mod1(i, end)]
                else
                    label.text = "─"
                    label.color = :gray
                end
            end
            
            # Обновляем статус
            app.status_label.text = "✓ Поверхность $idx добавлена: $equation_str"
            app.status_label.color = :darkgreen
            # app.status_label.backgroundcolor = (:lightgreen, 0.3)

            # Очищаем поле ввода
            app.input_field.stored_string[] = ""
            
        catch e
            app.status_label.text = "❌ Ошибка: неверное уравнение"
            app.status_label.color = :darkred
            #app.status_label.backgroundcolor = (:lightcoral, 0.3)
            println("Ошибка при парсинге уравнения: $e")
        end
    else
        app.status_label.text = "⚠️ Введите уравнение поверхности"
        app.status_label.color = :darkorange
        # app.status_label.backgroundcolor = (:orange, 0.3)
    end
end

function plot_surface!(app, f::Function, color::Symbol, idx)
    # Создаем сетку для визуализации
    n = 40
    x_range = range(-2.5, 2.5, length=n)
    y_range = range(-2.5, 2.5, length=n)
    z_range = range(-2.5, 2.5, length=n)
    
    # Вычисляем значения функции в каждой точке сетки
    values = zeros(Float64, n, n, n)
    for i in 1:n, j in 1:n, k in 1:n
        values[i, j, k] = f(x_range[i], y_range[j], z_range[k])
    end
    
    # Визуализируем изоповерхность
    surface_plot = mesh!(app.ax, values, .+ x_range, .+ y_range, .+ z_range, 
                        algorithm = :iso, isovalue = 0,
                        color = color, transparency = true, alpha = 0.3,
                        shading = true)
    push!(app.surface_plots, surface_plot)
    
    # Добавляем название поверхности
    text_offset = 2.8
    text_plot = text!(app.ax, "S$idx", 
                     position = Point3f(0, 0, text_offset), 
                     color = color, fontsize = 24,
                     font = :bold,
                     align = (:center, :center))
    push!(app.surface_plots, text_plot)
    
    # Добавляем координатные оси для наглядности
    if idx == 1
        lines!(app.ax, [-3, 3], [0, 0], [0, 0], color = :black, linewidth = 1, linestyle = :dash)
        lines!(app.ax, [0, 0], [-3, 3], [0, 0], color = :black, linewidth = 1, linestyle = :dash)
        lines!(app.ax, [0, 0], [0, 0], [-3, 3], color = :black, linewidth = 1, linestyle = :dash)
    end
end

function find_intersection_points(f1::Function, f2::Function; 
                                 resolution = 40, 
                                 tolerance = 0.2)
    points = []
    
    # Создаем сетку для поиска пересечений
    x_range = range(-2.5, 2.5, length=resolution)
    y_range = range(-2.5, 2.5, length=resolution)
    z_range = range(-2.5, 2.5, length=resolution)
    
    for x in x_range, y in y_range, z in z_range
        if abs(f1(x, y, z)) < tolerance && abs(f2(x, y, z)) < tolerance
            push!(points, Point3f(x, y, z))
        end
    end
    
    return points
end

function compute_and_plot_intersections!(app)
    if length(app.surfaces) >= 2
        # Очищаем предыдущие пересечения
        for intersection in app.current_intersections
            delete!(app.ax, intersection)
        end
        app.current_intersections = []
        
        intersection_count = 0
        
        # Находим пересечения для всех пар поверхностей
        for i in 1:length(app.surfaces)
            for j in i+1:length(app.surfaces)
                points = find_intersection_points(app.surfaces[i], app.surfaces[j])
                
                if !isempty(points)
                    # Удаляем дубликаты (группируем близкие точки)
                    unique_points = []
                    for p in points
                        if all(norm(p - q) > 0.3 for q in unique_points)
                            push!(unique_points, p)
                        end
                    end
                    
                    if !isempty(unique_points)
                        # Визуализируем точки пересечения
                        scatter_plot = scatter!(app.ax, unique_points, 
                                               color = :yellow, 
                                               markersize = 15,
                                               glowwidth = 4,
                                               glowcolor = :white)
                        push!(app.current_intersections, scatter_plot)
                        
                        # Пытаемся соединить точки в линию
                        if length(unique_points) > 1
                            # Сортируем точки для лучшей визуализации
                            sorted_points = sort_points_for_line(unique_points)
                            line_plot = lines!(app.ax, sorted_points, 
                                              color = :cyan, 
                                              linewidth = 4)
                            push!(app.current_intersections, line_plot)
                        end
                        
                        intersection_count += 1
                    end
                end
            end
        end
        
        if intersection_count > 0
            app.status_label.text = "✓ Найдено $intersection_count линий пересечения"
            app.status_label.color = :darkgreen
            app.status_label.backgroundcolor = (:lightgreen, 0.3)
        else
            app.status_label.text = "⚠️ Пересечения не найдены"
            app.status_label.color = :darkorange
            app.status_label.backgroundcolor = (:orange, 0.3)
        end
    else
        app.status_label.text = "⚠️ Добавьте минимум 2 поверхности (сейчас: $(length(app.surfaces)))"
        app.status_label.color = :darkorange
        app.status_label.backgroundcolor = (:orange, 0.3)
    end
end

function sort_points_for_line(points)
    # Простая сортировка точек для линии
    if length(points) <= 2
        return points
    end
    
    # Начинаем с первой точки
    sorted = [points[1]]
    remaining = points[2:end]
    
    while !isempty(remaining)
        current = sorted[end]
        # Находим ближайшую точку
        distances = [norm(current - p) for p in remaining]
        idx = argmin(distances)
        push!(sorted, remaining[idx])
        deleteat!(remaining, idx)
    end
    
    return sorted
end

function clear_all!(app)
    # Очищаем оси
    empty!(app.ax.scene)
    
    # Очищаем данные
    empty!(app.surfaces)
    empty!(app.surface_plots)
    app.current_intersections = []
    
    # Очищаем список поверхностей
    for label in app.surface_labels
        label.text = "─"
        label.color = :gray
    end
    
    # Восстанавливаем оси
    ax = app.ax
    ax.title = "3D Визуализация поверхностей и их пересечений"
    ax.limits = (-3, 3, -3, 3, -3, 3)
    
    # Обновляем статус
    app.status_label.text = "Все поверхности удалены. Введите новое уравнение."
    app.status_label.color = :darkgreen
    app.status_label.backgroundcolor = (:lightgreen, 0.3)
end

function run_app()
    app = SurfaceIntersectionApp()
    display(app.fig)
    return app
end

# Примеры уравнений для копирования
println("="^60)
println("3D SURFACE INTERSECTION VISUALIZER")
println("="^60)
println("\n📝 ПРИМЕРЫ УРАВНЕНИЙ (копируйте и вставляйте):")
println("  • Сфера:         x^2 + y^2 + z^2 - 4")
println("  • Цилиндр:       x^2 + y^2 - 4")
println("  • Параболоид:    z - x^2 - y^2")
println("  • Гиперболоид:   x^2 + y^2 - z^2 - 1")
println("  • Плоскость:     x + y + z - 2")
println("  • Эллипсоид:     x^2/4 + y^2/4 + z^2 - 1")
println("  • Конус:         x^2 + y^2 - z^2")
println("\n🎮 УПРАВЛЕНИЕ:")
println("  • Левая кнопка мыши: вращение")
println("  • Правая кнопка мыши: масштабирование")
println("  • Колесико: приближение/отдаление")
println("="^60)

# Запуск приложения
app = run_app()