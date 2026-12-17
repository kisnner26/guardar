import SwiftUI
import CoreImage.CIFilterBuiltins

struct FichaView: View {
    let registro: Registro
    @ObservedObject var historial: Historial
    @Environment(\.dismiss) private var dismiss
    @State private var nota = ""
    @State private var coleccion = ""
    @State private var codigo: CGImage?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(registro.titulo.isEmpty ? registro.fuente : registro.titulo)
                        .font(.title2.bold()).textSelection(.enabled)
                    Text(registro.link).font(.caption.monospaced()).textSelection(.enabled)
                    HStack {
                        if let url = URL(string: registro.link) {
                            Link("abrir original", destination: url)
                        }
                        Spacer()
                        Button(codigo == nil ? "mostrar qr" : "ocultar qr") {
                            codigo = codigo == nil ? generarQR() : nil
                        }
                    }
                    if let codigo {
                        Image(decorative: codigo, scale: 1).interpolation(.none).resizable()
                            .scaledToFit().padding(18).background(.white).frame(maxWidth: 270)
                            .accessibilityLabel("código qr del enlace")
                    }
                    TextField("colección", text: $coleccion)
                        .textFieldStyle(.roundedBorder)
                    let nombres = Set(historial.items.compactMap(\.coleccion)).subtracting([""]).sorted()
                    if !nombres.isEmpty {
                        ScrollView(.horizontal) {
                            HStack {
                                ForEach(nombres, id: \.self) { nombre in
                                    Button(nombre) { coleccion = nombre }.buttonStyle(.bordered)
                                }
                            }
                        }
                    }
                    TextField("nota personal", text: $nota, axis: .vertical)
                        .lineLimit(3...8).textFieldStyle(.roundedBorder)
                }.padding(22)
            }
            .navigationTitle("detalle").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("guardar") {
                        historial.editar(registro, nota: nota, coleccion: coleccion)
                        dismiss()
                    }
                }
            }
        }
        .onAppear {
            nota = registro.nota ?? ""
            coleccion = registro.coleccion ?? ""
        }
    }

    private func generarQR() -> CGImage? {
        let filtro = CIFilter.qrCodeGenerator()
        filtro.message = Data(registro.link.utf8)
        guard let salida = filtro.outputImage else { return nil }
        return CIContext().createCGImage(salida, from: salida.extent)
    }
}
