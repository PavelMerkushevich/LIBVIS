using GLMakie
using Symbolics
using RuntimeGeneratedFunctions
using Observables: throttle
using Meshing, GeometryBasics # Для гладких поверхностей

RuntimeGeneratedFunctions.init(@__MODULE__)

# --- Математический движок ---
@variables x y z
function parse_inequality_to_f0(str)
    str = replace(str, " " => "")
    try
        op, lhs_str, rhs_str = nothing, "", "0"
        for check_op in [">=", "<=", ">", "<", "="]
            if occursin(check_op, str)
                op = check_op
                parts = split(str, check_op); lhs_str, rhs_str = parts[1], parts[2]; break
            end
        end
        lhs = eval(quote let x=$x, y=$y, z=$z; $(Meta.parse(lhs_str)) end end)
        rhs = eval(quote let x=$x, y=$y, z=$z; $(Meta.parse(rhs_str)) end end)
        # Всегда приводим к виду F(x,y,z) <= 0 для тела
        final_expr = (op == ">" || op == ">=") ? rhs - lhs : lhs - rhs
        return build_function(Symbolics.Num(final_expr), x, y, z, expression=Val{false})
    catch e
        @warn "Ошибка в формуле: $str"; return nothing
    end
end

# --- Интерфейс ---
fig = Figure(size = (1200, 850), fontsize = 16)
ax = Axis3(fig[1, 1], title = "Гибридный CSG Конструктор", perspectiveness = 0.5, aspect = :data)

controls = fig[1, 2] = GridLayout(tellwidth = true, valign = :top)
colsize!(fig.layout, 2, Fixed(320))

textbox = Textbox(controls[1, 1], placeholder = "Пример: x^2 + y^2 < z", width = 300)
btn_add = Button(controls[2, 1], label = "Добавить границу/неравенство", buttoncolor = :lightblue)
btn_mode = Button(controls[3, 1], label = "РЕЖИМ: ГРАНИЦЫ (smooth)", buttoncolor = :lightgray)
btn_clr = Button(controls[4, 1], label = "Очистить всё", buttoncolor = :tomato)
Label(controls[5, 1], "Система:", halign = :left, font = :bold)
list_label = Label(controls[6, 1], "", halign = :left, word_wrap = true, color = :darkblue)

# --- Состояние ---
res_surf = 40 # Разрешение для быстрой полигонизации границ
res_body = 90 # Разрешение для гладкого тела
funcs = Observable(Function[])
func_strs = Observable(String[])
show_body = Observable(false)
surf_vis = lift(!, show_body)

limits = throttle(0.05, ax.finallimits)

# Массивы для Marching Cubes (границы)
surf_coords = lift(limits) do lim
    return (range(lim.origin[1], lim.origin[1] + lim.widths[1], length=res_surf),
            range(lim.origin[2], lim.origin[2] + lim.widths[2], length=res_surf),
            range(lim.origin[3], lim.origin[3] + lim.widths[3], length=res_surf))
end

# Массивы для Volume (тело)
body_coords = lift(limits) do lim
    xr = (lim.origin[1], lim.origin[1] + lim.widths[1])
    yr = (lim.origin[2], lim.origin[2] + lim.widths[2])
    zr = (lim.origin[3], lim.origin[3] + lim.widths[3])
    return (range(xr[1], xr[2], length=res_body), range(yr[1], yr[2], length=res_body), 
            range(zr[1], zr[2], length=res_body), xr, yr, zr)
end

# --- Отдельные гладкие поверхности (Marching Cubes) ---
plots_cache = []

on(btn_add.clicks) do _
    str = textbox.stored_string[]
    f = parse_inequality_to_f0(str)
    isnothing(f) && return
    push!(funcs[], f); push!(func_strs[], str); notify(funcs); list_label.text = join(func_strs[], "\n")
    
    # Генерация гладкой сетки (Mesh) для границы F(x,y,z) = 0
    mesh_signal = lift(surf_coords) do (xs, ys, zs)
        # Шаг 1: Воксельный расчет F(x,y,z) на грубой сетке
        v_data = [Float32(f(xi, yi, zi)) for xi in xs, yi in ys, zi in zs]
        # Шаг 2: Marching Cubes превращает воксели в полигоны
        algo = MarchingCubes(iso=0.0)
        # Очистка от NaN для стабильности Meshing.jl
        v_data[isnan.(v_data)] .= 1.0f0 
        geo = GeometryBasics.mesh(Meshing.geometry(algo, v_data))
        
        # Шаг 3: Масштабирование координат сетки из [1..res] в [min..max]
        v_real = [Point3f(xs[1] + (p[1]-1)*(xs[end]-xs[1])/(res_surf-1),
                         ys[1] + (p[2]-1)*(ys[end]-ys[1])/(res_surf-1),
                         zs[1] + (p[3]-1)*(zs[end]-zs[1])/(res_surf-1)) for p in geo.position]
        return GeometryBasics.mesh(v_real, geo.faces)
    end
    
    # Отрисовка гладкого меша
    p = mesh!(ax, mesh_signal, color = (:cornflowerblue, 0.4), 
              transparency=true, shading = FastShading, visible = surf_vis)
    push!(plots_cache, p)
end

# --- Расчет тела (Пересечение, Гладкие Воксели) ---
body_voxels = lift(body_coords, funcs, show_body) do (xs, ys, zs, _...), fs, mode
    data = fill(1.0f0, res_body, res_body, res_body)
    (!mode || isempty(fs)) && return data
    for (i, xi) in enumerate(xs), (j, yi) in enumerate(ys), (k, zi) in enumerate(zs)
        v = -Inf32
        for f in fs; v = max(v, Float32(f(xi, yi, zi))); end
        data[i,j,k] = v
    end
    return data
end

# Отрисовка Тела (Гладкий volume)
volume!(ax, lift(c->c[4], body_coords), lift(c->c[5], body_coords), lift(c->c[6], body_coords),
        body_voxels, algorithm = :iso, isovalue = 0.0, isorange = 0.015, # Тонкий isorange делает вид пластика
        colormap = :viridis, alpha = 0.95, visible = show_body)

# --- Логика кнопок ---
on(btn_mode.clicks) do _
    show_body[] = !show_body[]
    btn_mode.label = show_body[] ? "РЕЖИМ: ТЕЛО (CSG)" : "РЕЖИМ: ГРАНИЦЫ (smooth)"
    btn_mode.buttoncolor = show_body[] ? :gold : :lightgray
end

on(btn_clr.clicks) do _
    for p in plots_cache; delete!(ax, p); end
    empty!(plots_cache); empty!(funcs[]); empty!(func_strs[])
    notify(funcs); list_label.text = ""; show_body[] = false
end

limits!(ax, -5, 5, -5, 5, -5, 5)
display(fig)