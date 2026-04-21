using GLMakie

fig = Figure(size = (1200, 800))
ax = Axis3(fig[1, 1], aspect = :data)

controls = fig[1, 2] = GridLayout(tellheight = false)
tb = Textbox(controls[1, 1], placeholder = "x^2 + y^2", width = 200)
btn = Button(controls[2, 1], label = "Построить")

n = 100
xs = Observable(range(-10, 10, length=n))
ys = Observable(range(-10, 10, length=n))
z_data = Observable(zeros(n, n))

surface!(ax, xs, ys, z_data, colormap = :viridis)

function rebuild_graph(str)
    try
        # Создаем функцию один раз
        f_expr = Meta.parse("(x, y) -> " * str)
        f = eval(f_expr)
        
        # Считаем матрицу
        new_z = [Float32(f(xi, yi)) for xi in xs[], yi in ys[]]
        z_data[] = new_z
    catch e
        println("Ошибка: ", e)
    end
end

on(btn.clicks) do _
    rebuild_graph(tb.stored_string[])
end

display(fig)