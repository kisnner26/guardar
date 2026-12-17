import SwiftUI
import Charts

struct ActividadView: View {
    let registros: [Registro]
    @Environment(\.dismiss) private var dismiss

    private var semana: [Date] {
        let calendario = Calendar.current
        let hoy = calendario.startOfDay(for: Date())
        return (-6...0).compactMap { calendario.date(byAdding: .day, value: $0, to: hoy) }
    }

    private var autores: [(nombre: String, total: Int)] {
        Dictionary(grouping: registros.filter { !$0.autor.isEmpty }, by: \.autor)
            .map { (nombre: $0.key, total: $0.value.count) }
            .sorted { $0.total == $1.total ? $0.nombre < $1.nombre : $0.total > $1.total }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("archivos en la selección").font(.caption.monospaced())
                    Text(registros.reduce(0) { $0 + $1.cantidad }, format: .number)
                        .font(.system(.largeTitle, design: .rounded, weight: .black))
                    let videos = registros.filter(\.esVideo).count
                    let fotos = registros.filter { !$0.esVideo }.reduce(0) { $0 + $1.cantidad }
                    Text("\(videos) videos   /   \(fotos) fotos").font(.subheadline)
                    Divider()
                    Text("últimos 7 días").font(.headline)
                    let dias = Dictionary(grouping: registros) { Calendar.current.startOfDay(for: $0.fecha) }
                    Chart(semana, id: \.self) { dia in
                        let cantidad = dias[dia, default: []].reduce(0) { $0 + $1.cantidad }
                        BarMark(x: .value("día", dia, unit: .day), y: .value("archivos", cantidad))
                            .foregroundStyle(.tint).cornerRadius(5)
                            .annotation(position: .top) { Text("\(cantidad)").font(.caption2) }
                    }
                    .chartXAxis {
                        AxisMarks(values: semana) { _ in AxisValueLabel(format: .dateTime.weekday(.narrow)) }
                    }
                    .chartYAxis(.hidden).frame(height: 180).padding(.top, 18)
                    if !autores.isEmpty {
                        Divider()
                        Text("autores por publicación").font(.headline)
                        ForEach(autores.prefix(5), id: \.nombre) { autor in
                            LabeledContent(autor.nombre, value: autor.total, format: .number)
                        }
                    }
                    Text("se cuentan los enlaces del historial filtrado. repetir un enlace actualiza su fecha.")
                        .font(.caption).foregroundStyle(.secondary)
                }.padding(20).cristal(30).padding(14)
            }
            .background { Paisaje() }
            .navigationTitle("actividad").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("cerrar") { dismiss() } }
        }
    }
}
