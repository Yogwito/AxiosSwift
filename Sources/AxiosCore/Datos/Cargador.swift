import Foundation

/// Tipo de archivo del manual o de señales. Se detecta por el contenido, no por el nombre.
public enum TipoArchivo: String {
    case lexico
    case reglas
    case senales
    case vocabEs = "vocab_es"
}

/// Línea del archivo que no se pudo cargar. `linea` cuenta desde 1 e incluye comentarios.
public struct ErrorLinea: Equatable {
    public var linea: Int
    public var contenido: String
    public var motivo: String

    public init(linea: Int, contenido: String, motivo: String) {
        self.linea = linea
        self.contenido = contenido
        self.motivo = motivo
    }
}

public struct ResultadoCarga: Equatable {
    public var tipo: TipoArchivo
    /// Filas nuevas en la BD (en el léxico, una por lengua) y correcciones aplicadas.
    public var nuevas: Int
    /// Filas que ya estaban vigentes y correcciones ya aplicadas.
    public var omitidas: Int
    /// Filas de `vocab_es` que ya estaban con otro lema o rasgos y se actualizaron.
    public var actualizadas: Int
    public var errores: [ErrorLinea]
    /// Líneas que se cargaron pero merecen atención (una forma de `vocab_es` que cambia
    /// de categoría). No son errores: la línea entró.
    public var avisos: [ErrorLinea]
    public var cargaId: Int64
    /// Versión del manual detectada en el archivo, si la trae.
    public var version: String?

    public init(
        tipo: TipoArchivo, nuevas: Int, omitidas: Int, errores: [ErrorLinea], cargaId: Int64,
        version: String? = nil, actualizadas: Int = 0, avisos: [ErrorLinea] = []
    ) {
        self.tipo = tipo
        self.nuevas = nuevas
        self.omitidas = omitidas
        self.actualizadas = actualizadas
        self.errores = errores
        self.avisos = avisos
        self.cargaId = cargaId
        self.version = version
    }

    /// Errores que se guardan en `carga.errores` y que muestra la CLI. Un archivo con un
    /// millón de líneas rotas daba 74 MB de salida y una celda de 69 MB en la BD
    /// (auditoría de robustez, N3); `errores` conserva todos y su cantidad es el total.
    public static let maximoErroresListados = 50

    /// "línea N: motivo" de los primeros `maximoErroresListados` errores y, si hay más,
    /// "…y N más".
    public var resumenErrores: [String] {
        var lineas = errores.prefix(Self.maximoErroresListados).map { "línea \($0.linea): \($0.motivo)" }
        let resto = errores.count - Self.maximoErroresListados
        if resto > 0 {
            lineas.append("…y \(resto) más")
        }
        return lineas
    }
}

/// Errores que impiden cargar el archivo completo. Los problemas de una sola
/// línea no lanzan: se devuelven en `ResultadoCarga.errores`.
public enum ErrorCarga: Error, Equatable {
    case archivoNoEncontrado(String)
    case esCarpeta(String)
    case sinPermisoLectura(String)
    case noEsUTF8(String)
    case formatoDesconocido(String)
}

/// Problema de una línea concreta; se convierte en `ErrorLinea`.
private struct ProblemaLinea: Error {
    var motivo: String
    init(_ motivo: String) { self.motivo = motivo }
}

/// Lo que la carga de un archivo de `vocab_es` necesita saber del archivo entero.
private struct ContextoVocab {
    /// Forma → categorías que le da el archivo ("" si va sin categoría).
    var categorias: [String: Set<String>] = [:]
    /// Si un archivo con el mismo nombre ya se había cargado.
    var recarga = false
    /// Formas y categorías ya procesadas en esta carga.
    var vistas = Set<String>()

    init() {}

    init(_ lineas: [String], recarga: Bool) {
        self.recarga = recarga
        for linea in lineas {
            let campos = linea.split(separator: "|", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
            guard campos.count == 4, !campos[0].isEmpty, !campos[0].hasPrefix("#") else { continue }
            categorias[campos[0], default: []].insert(campos[2])
        }
    }

    static func clave(_ forma: String, _ categoria: String) -> String {
        forma + "\u{1F}" + categoria
    }
}

/// Resultado de procesar una línea válida.
private struct Conteo {
    var nuevas = 0
    var omitidas = 0
    var actualizadas = 0

    mutating func sumar(_ insertada: Bool) {
        if insertada { nuevas += 1 } else { omitidas += 1 }
    }
}

extension BaseDatos {
    /// Voz de una señal cuya lengua no se identificó (señal 6 de la semana 1).
    public static let vozDesconocida = "desconocida"

    @discardableResult
    public func cargar(ruta: String) throws -> ResultadoCarga {
        try cargar(archivo: URL(fileURLWithPath: ruta))
    }

    /// Carga un archivo del manual (léxico, reglas, vocabulario) o de señales y
    /// correcciones. Todo ocurre en una transacción; una línea mal formada se
    /// reporta con su número y la carga sigue con las demás.
    @discardableResult
    public func cargar(archivo: URL) throws -> ResultadoCarga {
        let lineas = try leerLineas(archivo)
        let (tipo, version) = try detectarTipo(lineas, nombre: archivo.lastPathComponent)

        return try transaccion {
            let cargaId = try crearCarga(archivo: archivo.lastPathComponent, tipo: tipo.rawValue, version: version)
            var conteo = Conteo()
            var errores: [ErrorLinea] = []
            var avisos: [ErrorLinea] = []
            var vocab = tipo == .vocabEs
                ? try ContextoVocab(lineas, recarga: cargadoAntes(archivo: archivo.lastPathComponent, id: cargaId))
                : ContextoVocab()

            for (indice, linea) in lineas.enumerated() {
                let limpia = linea.trimmingCharacters(in: .whitespaces)
                if limpia.isEmpty || limpia.hasPrefix("#") { continue }

                let campos = limpia
                    .split(separator: "|", omittingEmptySubsequences: false)
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                do {
                    // SQLite corta el texto en el primer NUL: "an\0teka" se guardaba como
                    // "an" (auditoría de robustez, B1).
                    guard !linea.unicodeScalars.contains("\0") else {
                        throw ProblemaLinea("carácter nulo en la línea")
                    }
                    switch tipo {
                    case .lexico: try procesarLexico(campos, cargaId: cargaId, conteo: &conteo)
                    case .reglas: try procesarRegla(campos, cargaId: cargaId, conteo: &conteo)
                    case .vocabEs:
                        if let aviso = try procesarVocab(campos, conteo: &conteo, contexto: &vocab) {
                            avisos.append(ErrorLinea(linea: indice + 1, contenido: linea, motivo: aviso))
                        }
                    case .senales: try procesarSenalOCorreccion(campos, cargaId: cargaId, conteo: &conteo)
                    }
                } catch let problema as ProblemaLinea {
                    errores.append(ErrorLinea(linea: indice + 1, contenido: linea, motivo: problema.motivo))
                } catch let ErrorBD.sql(mensaje) {
                    errores.append(ErrorLinea(
                        linea: indice + 1, contenido: linea, motivo: "error de base de datos: \(mensaje)"
                    ))
                }
            }

            let resultado = ResultadoCarga(
                tipo: tipo, nuevas: conteo.nuevas, omitidas: conteo.omitidas,
                errores: errores, cargaId: cargaId, version: version,
                actualizadas: conteo.actualizadas, avisos: avisos
            )
            try cerrarCarga(id: cargaId, filas: conteo.nuevas, errores: resultado.resumenErrores)
            return resultado
        }
    }

    // MARK: - Lectura y detección

    /// Lee el archivo como UTF-8, quita el BOM y el "\r" final de cada línea.
    /// Una carpeta o un archivo sin permiso de lectura se reportan como tales, no como
    /// "no se encontró" (auditoría de robustez, B4).
    private func leerLineas(_ archivo: URL) throws -> [String] {
        let ruta = archivo.path
        var esCarpeta: ObjCBool = false
        guard FileManager.default.fileExists(atPath: ruta, isDirectory: &esCarpeta) else {
            throw ErrorCarga.archivoNoEncontrado(ruta)
        }
        if esCarpeta.boolValue {
            throw ErrorCarga.esCarpeta(ruta)
        }
        guard FileManager.default.isReadableFile(atPath: ruta) else {
            throw ErrorCarga.sinPermisoLectura(ruta)
        }
        let datos: Data
        do {
            datos = try Data(contentsOf: archivo)
        } catch {
            throw ErrorCarga.archivoNoEncontrado(ruta)
        }
        guard var contenido = String(data: datos, encoding: .utf8) else {
            throw ErrorCarga.noEsUTF8(archivo.path)
        }
        if contenido.hasPrefix("\u{FEFF}") {
            contenido.removeFirst()
        }
        // "\r\n" es un solo Character en Swift: se parte por escalares para separar ambos.
        return contenido.unicodeScalars
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { escalares in
                var linea = String(String.UnicodeScalarView(escalares))
                if linea.hasSuffix("\r") { linea.removeLast() }
                return linea
            }
    }

    private func detectarTipo(_ lineas: [String], nombre: String) throws -> (TipoArchivo, String?) {
        let utiles = lineas.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let version = extraerVersion(utiles.filter { $0.hasPrefix("#") })

        if let primera = utiles.first {
            if primera.hasPrefix("#lexico") { return (.lexico, version) }
            if primera.hasPrefix("#reglas") { return (.reglas, version) }
            if primera.hasPrefix("#vocab_es") { return (.vocabEs, version) }
        }
        if utiles.contains(where: { $0.hasPrefix("SENAL|") || $0.hasPrefix("CORRECCION|") }) {
            return (.senales, version)
        }
        throw ErrorCarga.formatoDesconocido(nombre)
    }

    /// Versión del manual: lo que sigue a "version=" (cabecera) o a "versión " (comentario).
    private func extraerVersion(_ comentarios: [String]) -> String? {
        for linea in comentarios {
            for marca in ["version=", "versión "] {
                guard let rango = linea.range(of: marca) else { continue }
                let resto = linea[rango.upperBound...]
                let valor = resto.prefix { !$0.isWhitespace && $0 != "|" }
                if !valor.isEmpty { return String(valor) }
            }
        }
        return nil
    }

    // MARK: - Proceso por tipo

    private func exigirCampos(_ campos: [String], _ cantidad: Int, formato: String) throws {
        guard campos.count == cantidad else {
            throw ProblemaLinea("se esperaban \(cantidad) campos (\(formato)) y hay \(campos.count)")
        }
    }

    private func lenguaDestino(_ texto: String) throws -> Lengua {
        guard let lengua = Lengua(rawValue: texto.lowercased()), lengua != .es else {
            throw ProblemaLinea("lengua no válida: '\(texto)' (debe ser kethari u ozh)")
        }
        return lengua
    }

    /// Ninguna palabra puede pasar de `Corrector.maximoLetras`, el mismo límite que tiene
    /// una palabra de la pregunta. Una palabra de un millón de letras en el léxico hacía
    /// que el corrector tardara días con cualquier errata (auditoría de robustez, X1).
    private func exigirPalabrasCortas(_ textos: [String]) throws {
        let maximo = Corrector.maximoLetras
        for texto in textos {
            for palabra in texto.split(whereSeparator: { $0.isWhitespace }) where palabra.count > maximo {
                throw ProblemaLinea("palabra de más de \(maximo) letras: '\(palabra.prefix(20))…'")
            }
        }
    }

    private func procesarLexico(_ campos: [String], cargaId: Int64, conteo: inout Conteo) throws {
        try exigirCampos(campos, 4, formato: "es|kethari|ozh|categoria")
        let es = campos[0]
        guard !es.isEmpty else { throw ProblemaLinea("falta la palabra en español") }
        try exigirPalabrasCortas([es, campos[1], campos[2]])
        let categoria = campos[3].isEmpty ? nil : campos[3]

        let formas: [(Lengua, String)] = [(.kethari, campos[1]), (.ozh, campos[2])].filter { !$0.1.isEmpty }
        guard !formas.isEmpty else {
            throw ProblemaLinea("'\(es)' no tiene traducción en ninguna lengua")
        }
        // La línea entra entera o no entra: si Ozh choca con una forma vigente, la de
        // Kethari de la misma línea tampoco se queda.
        var linea = Conteo()
        do {
            try transaccion {
                for (lengua, forma) in formas {
                    linea.sumar(try insertarLexico(
                        es: es, lengua: lengua, forma: forma, categoria: categoria, cargaId: cargaId
                    ))
                }
            }
        } catch let choque as FormaVigenteDistinta {
            throw ProblemaLinea(
                "'\(choque.es)' ya es '\(choque.vigente)' en \(choque.lengua.rawValue); para cambiarla use CORRECCION"
            )
        }
        conteo.nuevas += linea.nuevas
        conteo.omitidas += linea.omitidas
    }

    private func procesarRegla(_ campos: [String], cargaId: Int64, conteo: inout Conteo) throws {
        try exigirCampos(campos, 3, formato: "lengua|clave|valor")
        let lengua = try lenguaDestino(campos[0])
        guard !campos[1].isEmpty else { throw ProblemaLinea("falta la clave de la regla") }
        guard !campos[2].isEmpty else { throw ProblemaLinea("falta el valor de la regla '\(campos[1])'") }
        // Una base que el validador no acepta se trataba luego como si faltara, sin
        // avisar al cargarla (auditoría de robustez, R3). El rango es el del validador.
        if campos[1] == "base" {
            let rango = Cifras.basesValidas
            guard let base = Int(campos[2]), rango.contains(base) else {
                throw ProblemaLinea(
                    "base no válida: '\(campos[2])' (debe ser un entero entre \(rango.lowerBound) y \(rango.upperBound))"
                )
            }
        }
        conteo.sumar(try insertarRegla(lengua: lengua, clave: campos[1], valor: campos[2], cargaId: cargaId))
    }

    /// Guarda una línea de `vocab_es`. Devuelve un aviso si la forma cambia de categoría.
    private func procesarVocab(
        _ campos: [String], conteo: inout Conteo, contexto: inout ContextoVocab
    ) throws -> String? {
        try exigirCampos(campos, 4, formato: "forma|lema|categoria|rasgos")
        let forma = campos[0]
        guard !forma.isEmpty else { throw ProblemaLinea("falta la forma") }
        try exigirPalabrasCortas([forma])
        func opcional(_ s: String) -> String? { s.isEmpty ? nil : s }
        let categoria = opcional(campos[2])

        // Si el archivo repite forma y categoría, vale la primera línea, como antes: así
        // recargar el mismo archivo no "actualiza" la fila una y otra vez.
        guard contexto.vistas.insert(ContextoVocab.clave(forma, campos[2])).inserted else {
            conteo.omitidas += 1
            return nil
        }
        switch try insertarVocab(forma: forma, lema: opcional(campos[1]), categoria: categoria, rasgos: opcional(campos[3])) {
        case .omitida:
            conteo.omitidas += 1
            return nil
        case .actualizada:
            conteo.actualizadas += 1
            return nil
        case .nueva:
            conteo.nuevas += 1
        }

        // Una forma puede tener varias categorías ("un": artículo en vocab_es y numeral en
        // numeros_es; "-amos": presente y pasado), así que solo se avisa al recargar un
        // archivo que ya se cargó, y solo por categorías que este archivo ya no le da.
        guard contexto.recarga else { return nil }
        let delArchivo = contexto.categorias[forma] ?? []
        let anteriores = try categoriasVocab(forma: forma).filter { !delArchivo.contains($0 ?? "") }
        guard !anteriores.isEmpty else { return nil }
        let antes = anteriores.map { "'\($0 ?? "sin categoría")'" }.joined(separator: ", ")
        return "'\(forma)' cambia de categoría: ya estaba como \(antes) y se agrega como '\(categoria ?? "sin categoría")'; "
            + "la fila anterior se conserva"
    }

    private func procesarSenalOCorreccion(_ campos: [String], cargaId: Int64, conteo: inout Conteo) throws {
        switch campos[0] {
        case "SENAL":
            try exigirCampos(campos, 5, formato: "SENAL|dia|voz|transcripcion|salida")
            guard let dia = Int(campos[1]), dia > 0 else {
                throw ProblemaLinea("día no válido: '\(campos[1])' (debe ser un entero mayor que 0)")
            }
            let voz = campos[2].lowercased()
            guard !voz.isEmpty else { throw ProblemaLinea("falta la voz de la señal") }
            // Una voz inventada ("pepito") o "es" se guardaba sin aviso (auditoría de robustez, B4).
            let lengua = Lengua(rawValue: voz)
            guard voz == BaseDatos.vozDesconocida || (lengua != nil && lengua != .es) else {
                throw ProblemaLinea(
                    "voz no válida: '\(campos[2])' (debe ser kethari, ozh o \(BaseDatos.vozDesconocida))"
                )
            }
            let salida = campos[4].isEmpty ? nil : campos[4]
            conteo.sumar(try insertarSenal(
                dia: dia, voz: voz, transcripcion: campos[3], salida: salida, cargaId: cargaId
            ))

        case "CORRECCION":
            try exigirCampos(campos, 5, formato: "CORRECCION|lengua|palabra|anterior|nuevo")
            let lengua = try lenguaDestino(campos[1])
            let (palabra, anterior, nuevo) = (campos[2], campos[3], campos[4])
            guard !palabra.isEmpty, !anterior.isEmpty, !nuevo.isEmpty else {
                throw ProblemaLinea("la corrección necesita palabra, significado anterior y nuevo")
            }
            switch try corregirSignificado(
                lengua: lengua, forma: palabra, anterior: anterior, nuevo: nuevo, cargaId: cargaId
            ) {
            case .aplicada: conteo.nuevas += 1
            case .yaAplicada: conteo.omitidas += 1
            case .noEncontrada:
                throw ProblemaLinea("no se encontró '\(palabra)' = '\(anterior)' vigente en \(lengua.rawValue)")
            }

        default:
            throw ProblemaLinea("línea no reconocida: se esperaba SENAL|... o CORRECCION|...")
        }
    }
}
