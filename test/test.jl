using GLMakie

# Grid
xs = range(-2, 2, length=50)
ys = range(-2, 2, length=50)

# Figure
fig = Figure(size=(900, 700))
ax = Axis3(fig[1, 1])

# Прямое вычисление для x+y
z_vals = [xi + yi for xi in xs, yi in ys]

surface!(ax, xs, ys, z_vals, colormap=:viridis)

ax.title = "z = x + y"
ax.xlabel = "x"
ax.ylabel = "y"
ax.zlabel = "z"

fig