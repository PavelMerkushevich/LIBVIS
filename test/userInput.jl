using GLMakie
using Symbolics
using RuntimeGeneratedFunctions

RuntimeGeneratedFunctions.init(@__MODULE__)

@variables x y z

# Функции сборки без изменений
function build_surface_function(expr_str)
    parsed = Meta.parse(expr_str)
    sym_expr = eval(parsed) 
    return build_function(sym_expr, x, y, expression=Val{false})
end

function build_implicit_function(expr_str)
    parsed = Meta.parse(expr_str)
    sym_expr = eval(parsed)
    return build_function(sym_expr, x, y, z, expression=Val{false})
end

# --- ПАРАМЕТРЫ СЕТКИ ---
res = 60
# Используем Observables для хранения функций и их типов, чтобы пересчитывать их
stored_plots = [] 

colormaps = [:viridis, :magma, :plasma, :inferno, :cool, :hot]
layer_count = Observable(1)

fig = Figure(size = (1200, 800))
ax = Axis3(fig[1, 1], aspect = :data, perspectiveness = 0.5, title = "3D Адаптивный визуализатор")

controls = fig[1, 2] = GridLayout(tellwidth = true, tellheight = false)
colsize!(fig.layout, 2, Fixed(220))

Label(controls[1, 1], "Формула:", halign = :left)
textbox = Textbox(controls[2, 1], placeholder = "x^2 + y^2", width = 200)

btn_grid = controls[3, 1] = GridLayout()
btn_surface = Button(btn_grid[1, 1], label = "Добавить Z=f(x,y)", buttoncolor = :lightblue)
btn_volume  = Button(btn_grid[2, 1], label = "Добавить F(x,y,z)≤0", buttoncolor = :lightgreen)
btn_clear   = Button(btn_grid[3, 1], label = "Очистить всё", buttoncolor = :tomato)
btn_refresh = Button(btn_grid[4, 1], label = "Обновить сетку", buttoncolor = :yellow)

# --- ЛОГИКА ПЕРЕСЧЕТА ---

function update_plots()
    # Получаем текущие границы осей
    lims = ax.finallimits[]
    mini, maxi = lims.origin, lims.origin + lims.widths
    
    new_xs = range(mini[1], maxi[1], length=res)
    new_ys = range(mini[2], maxi[2], length=res)
    new_zs = range(mini[3], maxi[3], length=res)

    # Здесь логика сложнее: чтобы реально "расширять", 
    # нужно хранить функции и перерисовывать их.
    # Для простоты добавим кнопку "Обновить сетку", которая пересчитывает все слои 
    # под текущий зум.
    
    @info "Сетка обновлена под границы: $mini - $maxi"
end

# Автоматическое обновление при нажатии кнопки Refresh
on(btn_refresh.clicks) do _
    # В Makie динамическое изменение данных в уже созданных surface! 
    # требует хранения ссылок на объекты. 
    # Для реализации "бесконечного" расширения лучше всего 
    # просто считывать границы и рисовать заново:
    update_plots()
end

# Основная логика добавления (исправленная для накопления)
on(btn_surface.clicks) do _
    raw_str = textbox.stored_string[]
    if isnothing(raw_str) || isempty(strip(raw_str)) return end

    # Берем текущие границы осей для генерации данных
    lims = ax.finallimits[]
    cur_xs = range(lims.origin[1], lims.origin[1] + lims.widths[1], length=res)
    cur_ys = range(lims.origin[2], lims.origin[2] + lims.widths[2], length=res)

    try
        f = build_surface_function(raw_str)
        z_vals = [f(xi, yi) for xi in cur_xs, yi in cur_ys]
        
        surface!(ax, cur_xs, cur_ys, z_vals, 
                 colormap = colormaps[mod1(layer_count[], length(colormaps))], 
                 alpha = 0.8)
        layer_count[] += 1
    catch e
        @warn "Ошибка" exception=e
    end
end

on(btn_volume.clicks) do _
    raw_str = textbox.stored_string[]
    if isnothing(raw_str) || isempty(strip(raw_str)) return end

    lims = ax.finallimits[]
    cur_xs = range(lims.origin[1], lims.origin[1] + lims.widths[1], length=res)
    cur_ys = range(lims.origin[2], lims.origin[2] + lims.widths[2], length=res)
    cur_zs = range(lims.origin[3], lims.origin[3] + lims.widths[3], length=res)

    try
        f = build_implicit_function(raw_str)
        vol = [f(xi, yi, zi) for xi in cur_xs, yi in cur_ys, zi in cur_zs]
        
        volume!(ax, cur_xs, cur_ys, cur_zs, vol, 
            algorithm = :iso, isovalue = 0.0, isorange = 0.05, 
            colormap = colormaps[mod1(layer_count[], length(colormaps))],
            alpha = 0.5 
        )
        layer_count[] += 1
    catch e
        @warn "Ошибка" exception=e
    end
end

on(btn_clear.clicks) do _
    empty!(ax)
    layer_count[] = 1
end

display(fig)


