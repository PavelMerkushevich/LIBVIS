using GLMakie

# --- 1. ПАРАМЕТРЫ ---
n = 500
r_sq = 15
r_val = sqrt(r_sq)
xs = range(-5, 5, length=n)
ys = range(-5, 5, length=n)
u = range(0, 2π, length=n)
v = range(0, 25, length=n)

# --- 2. ФУНКЦИИ ФИЛЬТРАЦИИ ---
# Эти функции возвращают матрицы данных: либо полные, либо "обкусанные" по условию
get_plane(full) = [ (full || xi^2 + yi^2 <= r_sq) ? 0.0 : NaN for xi in xs, yi in ys ]
get_parab(full) = [ (full || xi^2 + yi^2 <= r_sq) ? (xi^2 + yi^2 + 5) : NaN for xi in xs, yi in ys ]
get_cyl_z(full) = [ (full || vi <= 20.0) ? vi : NaN for ui in u, vi in v ]

# --- 3. ИНИЦИАЛИЗАЦИЯ OBSERVABLES ---
# По умолчанию показываем всё (true)
is_full = Observable(true)

plane_z = lift(is_full) do f; get_plane(f); end
parab_z = lift(is_full) do f; get_parab(f); end
cyl_z   = lift(is_full) do f; get_cyl_z(f); end

# Координаты цилиндра X и Y не меняются, поэтому их можно оставить обычными
cx = [r_val * cos(ui) for ui in u, vi in v]
cy = [r_val * sin(ui) for ui in u, vi in v]

# --- 4. ИНТЕРФЕЙС И ГРАФИК ---
fig = Figure(resolution = (1000, 900))
ax = Axis3(fig[1, 1], aspect = :data, title = "Объект, ограниченный поверхностями")

surface!(ax, xs, ys, plane_z, colormap = :Blues, alpha = 0.5)
surface!(ax, xs, ys, parab_z, colormap = :Reds, alpha = 0.5)
surface!(ax, cx, cy, cyl_z, colormap = :Greens, alpha = 0.5)

# Добавляем кнопку
btn = Button(fig[2, 1], label = "Переключить вид (Полный / Объект)", tellwidth = false)

# Логика нажатия
on(btn.clicks) do _
    is_full[] = !is_full[] # Инвертируем состояние (true <-> false)
end

display(fig)


#----------------

#-------------------



# using GLMakie

# # --- 1. ПАРАМЕТРЫ СЕТКИ ---
# n = 150 # Плотность сетки (можно еще увеличить для супер-гладкости)
# r_max = sqrt(15)

# # Сетка в полярных координатах
# rs = range(0, r_max, length=n)
# θs = range(0, 2π, length=n)

# # Преобразование в X и Y для плоскости и параболоида
# xs_polar = [r * cos(θ) for r in rs, θ in θs]
# ys_polar = [r * sin(θ) for r in rs, θ in θs]

# # --- 2. ДАННЫЕ (Observables) ---
# is_full = Observable(true)

# # Плоскость z = 0
# # Если full=true, рисуем до r=5 (как раньше), если false - только до r_max
# plane_z = lift(is_full) do f
#     return zeros(n, n)
# end

# # Параболоид z = x² + y² + 5 => z = r² + 5
# parab_z = lift(is_full) do f
#     return [r^2 + 5 for r in rs, θ in θs]
# end

# # Цилиндр (теперь он всегда идеально стыкуется)
# vs = range(0, 25, length=n)
# cyl_u = range(0, 2π, length=n)
# cx = [r_max * cos(u) for u in cyl_u, v in vs]
# cy = [r_max * sin(u) for u in cyl_u, v in vs]
# cz = lift(is_full) do f
#     # Ограничиваем высоту цилиндра от 0 до параболоида (15 + 5 = 20)
#     z_limit = f ? 25.0 : 20.0
#     return [v for u in cyl_u, v in vs if v <= z_limit] # Это упрощенно, ниже в surface исправим
# end
# # Для цилиндра проще пересчитать матрицу целиком в lift
# cyl_z_matrix = lift(is_full) do f
#     h_max = f ? 25.0 : 20.0
#     z_range = range(0, h_max, length=n)
#     return [z for u in cyl_u, z in z_range]
# end

# # --- 3. ВИЗУАЛИЗАЦИЯ ---
# fig = Figure(size = (1000, 800))
# ax = Axis3(fig[1, 1], aspect = :data, title = "Сглаженная модель (Полярные координаты)")

# # Отрисовка
# surface!(ax, xs_polar, ys_polar, plane_z, colormap = :Blues, alpha = 0.6)
# surface!(ax, xs_polar, ys_polar, parab_z, colormap = :Reds, alpha = 0.6)
# # Для цилиндра используем свои X и Y
# surface!(ax, cx, cy, cyl_z_matrix, colormap = :Greens, alpha = 0.6)

# # Кнопка
# btn = Button(fig[2, 1], label = "Обрезать / Показать всё", tellwidth = false)
# on(btn.clicks) do _
#     is_full[] = !is_full[]
# end

# display(fig)
