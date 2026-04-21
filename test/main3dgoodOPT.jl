using GLMakie
using Observables: throttle # Нужно для плавности

# 1. Снижаем n для интерактивности
n = 150 
r_sq = 15
is_full = Observable(true)

fig = Figure(size = (1000, 900))
ax = Axis3(fig[1, 1], aspect = :data)

# 2. ОПТИМИЗАЦИЯ: Тормозим обновление (обновлять не чаще чем каждые 0.02 сек)
# Это уберет "дребезг" при прокрутке
throttled_limits = throttle(0.02, ax.finallimits)

# 3. Динамические диапазоны
xs = lift(throttled_limits, is_full) do lim, full
    full ? range(lim.origin[1], lim.origin[1] + lim.widths[1], length=n) : range(-4, 4, length=n)
end

ys = lift(throttled_limits, is_full) do lim, full
    full ? range(lim.origin[2], lim.origin[2] + lim.widths[2], length=n) : range(-4, 4, length=n)
end

# 4. Пересчет только Z (самое тяжелое)
plane_z = lift(xs, ys, is_full) do x_rng, y_rng, full
    # Используем Float32 для скорости GPU
    [ (full || xi^2 + yi^2 <= r_sq) ? 0.0f0 : NaN32 for xi in x_rng, yi in y_rng ]
end

parab_z = lift(xs, ys, is_full) do x_rng, y_rng, full
    [ (full || xi^2 + yi^2 <= r_sq) ? Float32(xi^2 + yi^2 + 5) : NaN32 for xi in x_rng, yi in y_rng ]
end

# Цилиндр теперь считаем один раз для сетки n x n
u = range(0, 2π, length=n)
cx = [sqrt(r_sq) * cos(ui) for ui in u, i in 1:n]
cy = [sqrt(r_sq) * sin(ui) for ui in u, i in 1:n]

cyl_z = lift(throttled_limits, is_full) do lim, full
    z_min, z_max = lim.origin[3], lim.origin[3] + lim.widths[3]
    v_rng = full ? range(z_min, z_max, length=n) : range(0, 20, length=n)
    return [Float32(vi) for ui in u, vi in v_rng]
end

# 5. Отрисовка
surface!(ax, xs, ys, plane_z, colormap = :Blues, alpha = 0.5)
surface!(ax, xs, ys, parab_z, colormap = :Reds, alpha = 0.5)
surface!(ax, cx, cy, cyl_z,   colormap = :Greens, alpha = 0.5)

btn = Button(fig[2, 1], label = "Переключить вид", tellwidth = false)
on(btn.clicks) do _
    is_full[] = !is_full[]
end

# Фиксируем начальный вид
limits!(ax, -10, 10, -10, 10, -1, 25)

display(fig)