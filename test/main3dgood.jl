using GLMakie

# --- 1. ИНИЦИАЛИЗАЦИЯ ---
fig = Figure(resolution = (1000, 900))
# Важно: фиксируем limits, чтобы авто-масштабирование не создавало бесконечный цикл
ax = Axis3(fig[1, 1], aspect = :data, title = "Динамические поверхности")

r_sq = 15
is_full = Observable(true)

# --- 2. СЛЕДИМ ЗА ГРАНИЦАМИ ОСЕЙ ---
# Получаем текущие границы x, y и z из осей
# Мы добавляем небольшой запас (margin), чтобы края не "обрезались" визуально
limits = ax.finallimits 

# Создаем реактивные диапазоны на основе видимой области
# Если is_full = false, мы жестко ограничиваем диапазоны радиусом цилиндра
xs = lift(limits, is_full) do lim, full
    full ? range(lim.origin[1], lim.origin[1] + lim.widths[1], length=300) : range(-sqrt(r_sq), sqrt(r_sq), length=300)
end

ys = lift(limits, is_full) do lim, full
    full ? range(lim.origin[2], lim.origin[2] + lim.widths[2], length=300) : range(-sqrt(r_sq), sqrt(r_sq), length=300)
end

zs_v = lift(limits, is_full) do lim, full
    full ? range(lim.origin[3], lim.origin[3] + lim.widths[3], length=300) : range(0, 20, length=300)
end

# --- 3. ГЕНЕРАЦИЯ ДАННЫХ ---
# Плоскость
plane_z = lift(xs, ys, is_full) do x_rng, y_rng, full
    [ (full || xi^2 + yi^2 <= r_sq) ? 0.0 : NaN for xi in x_rng, yi in y_rng ]
end

# Параболоид
parab_z = lift(xs, ys, is_full) do x_rng, y_rng, full
    [ (full || xi^2 + yi^2 <= r_sq) ? (xi^2 + yi^2 + 5) : NaN for xi in x_rng, yi in y_rng ]
end

# Цилиндр (X и Y зависят от угла, Z от динамического zs_v)
u = range(0, 2π, length=300)
cx = [sqrt(r_sq) * cos(ui) for ui in u, i in 1:300]
cy = [sqrt(r_sq) * sin(ui) for ui in u, i in 1:300]

cyl_z = lift(zs_v, is_full) do v_rng, full
    [ (full || vi <= 20.0) ? vi : NaN for ui in u, vi in v_rng ]
end

# --- 4. ОТРИСОВКА ---
# Здесь мы передаем xs и ys тоже как Observable
surface!(ax, xs, ys, plane_z, colormap = :Blues, alpha = 0.5)
surface!(ax, xs, ys, parab_z, colormap = :Reds, alpha = 0.5)
surface!(ax, cx, cy, cyl_z,   colormap = :Greens, alpha = 0.5)

# --- 5. УПРАВЛЕНИЕ ---
btn = Button(fig[2, 1], label = "Переключить вид", tellwidth = false)
on(btn.clicks) do _
    is_full[] = !is_full[]
end

# Установим начальные лимиты, чтобы было за чем следить
limits!(ax, -10, 10, -10, 10, -2, 30)

display(fig)