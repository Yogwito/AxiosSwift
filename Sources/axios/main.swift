import Foundation
import AxiosCore

let directorioActual = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)

// Ruta de la BD: AXIOS_DB o "axios.db" en el directorio actual.
let rutaBD: String
if let variable = ProcessInfo.processInfo.environment["AXIOS_DB"], !variable.isEmpty {
    rutaBD = variable
} else {
    // Sin desempaquetado forzado: si la ruta no tiene representación en el sistema de
    // archivos, se usa la ruta tal cual (informe de seguridad 2, B6).
    let url = directorioActual.appendingPathComponent("axios.db")
    rutaBD = url.withUnsafeFileSystemRepresentation { $0.map { String(cString: $0) } } ?? url.path
}

let bd: BaseDatos
do {
    bd = try BaseDatos(ruta: rutaBD)
} catch {
    let detalle: String
    switch error {
    case ErrorBD.apertura(let m), ErrorBD.sql(let m), ErrorBD.esquema(let m): detalle = m
    default: detalle = "\(error)"
    }
    FileHandle.standardError.write(Data("No se pudo abrir la base de datos en \(rutaBD): \(detalle)\n".utf8))
    exit(1)
}

// El pipeline tiene la misma firma que CLI.Traductor. No registra nada: la CLI
// guarda cada pregunta una sola vez, también cuando el pipeline no pudo traducirla.
let cli = CLI(
    bd: bd, traductor: Pipeline.traducir,
    raizDatos: directorioActual.appendingPathComponent("data", isDirectory: true)
)
// Código de salida 1 si la orden falló (informe de seguridad 2, B3).
let resultado = cli.ejecutarConCodigo(Array(CommandLine.arguments.dropFirst()))
print(resultado.salida)
// exit() no ejecuta deinit: se cierra la BD a mano para que el -wal pase al archivo.
bd.cerrar()
exit(resultado.codigo)
