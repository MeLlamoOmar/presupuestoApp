import Foundation

nonisolated struct CategoryIconOption: Identifiable {
    let id: String
    let title: String
}

nonisolated struct CategoryIconGroup: Identifiable {
    let id: String
    let icons: [CategoryIconOption]
}

nonisolated enum CategoryIconCatalog {
    static let groups: [CategoryIconGroup] = [
        .init(id: "Hogar", icons: [
            .init(id: "house.fill", title: "Casa"),
            .init(id: "lightbulb.fill", title: "Electricidad"),
            .init(id: "drop.fill", title: "Agua"),
            .init(id: "wifi", title: "Internet"),
            .init(id: "sofa.fill", title: "Muebles"),
            .init(id: "wrench.and.screwdriver.fill", title: "Reparaciones")
        ]),
        .init(id: "Alimentación", icons: [
            .init(id: "fork.knife", title: "Comida"),
            .init(id: "cart.fill", title: "Supermercado"),
            .init(id: "cup.and.saucer.fill", title: "Café"),
            .init(id: "takeoutbag.and.cup.and.straw.fill", title: "Comida para llevar")
        ]),
        .init(id: "Transporte", icons: [
            .init(id: "bus.fill", title: "Autobús"),
            .init(id: "car.fill", title: "Automóvil"),
            .init(id: "fuelpump.fill", title: "Combustible"),
            .init(id: "bicycle", title: "Bicicleta"),
            .init(id: "airplane", title: "Viajes")
        ]),
        .init(id: "Salud", icons: [
            .init(id: "heart.fill", title: "Salud"),
            .init(id: "cross.case.fill", title: "Consultas"),
            .init(id: "pills.fill", title: "Medicamentos"),
            .init(id: "figure.run", title: "Ejercicio")
        ]),
        .init(id: "Ocio", icons: [
            .init(id: "popcorn.fill", title: "Cine"),
            .init(id: "gamecontroller.fill", title: "Videojuegos"),
            .init(id: "music.note", title: "Música"),
            .init(id: "tv.fill", title: "Televisión"),
            .init(id: "book.fill", title: "Libros"),
            .init(id: "pawprint.fill", title: "Mascotas")
        ]),
        .init(id: "Compras", icons: [
            .init(id: "bag.fill", title: "Compras"),
            .init(id: "tshirt.fill", title: "Ropa"),
            .init(id: "gift.fill", title: "Regalos"),
            .init(id: "iphone", title: "Tecnología")
        ]),
        .init(id: "Trabajo y educación", icons: [
            .init(id: "briefcase.fill", title: "Trabajo"),
            .init(id: "laptopcomputer", title: "Computadora"),
            .init(id: "graduationcap.fill", title: "Educación"),
            .init(id: "pencil", title: "Materiales")
        ]),
        .init(id: "Finanzas y otros", icons: [
            .init(id: "banknote.fill", title: "Dinero"),
            .init(id: "creditcard.fill", title: "Tarjeta"),
            .init(id: "building.columns.fill", title: "Banco"),
            .init(id: "chart.line.uptrend.xyaxis", title: "Inversiones"),
            .init(id: "plus.circle.fill", title: "Ingresos"),
            .init(id: "tag.fill", title: "Etiqueta"),
            .init(id: "ellipsis.circle.fill", title: "Otros"),
            .init(id: "repeat", title: "Suscripciones")
        ])
    ]
}
