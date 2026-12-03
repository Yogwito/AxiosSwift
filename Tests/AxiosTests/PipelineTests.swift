import XCTest
@testable import AxiosCore

/// La pregunta tal como llega, de punta a punta: P1 → P2 → P3 → P4, con los datos reales.
final class PipelineTests: XCTestCase {
    private func bdCompleta() throws -> BaseDatos {
        let bd = try BaseDatos(ruta: ":memory:")
        for archivo in [
            "lexico_v0.7.txt", "reglas_v0.7.txt", "vocab_es_v0.7.txt", "numeros_es_v0.7.txt",
            "espanol_sin_traduccion_v0.7.txt",
        ] {
            _ = try bd.cargar(archivo: archivoDatos(archivo))
        }
        return bd
    }

    private func traducir(_ pregunta: String, bd: BaseDatos) -> (registro: RegistroPregunta, traza: Traza) {
        var traza = Traza()
        let registro = Pipeline.traducir(pregunta, bd: bd, traza: &traza)
        return (registro, traza)
    }

    func testTieneLaFirmaQueEsperaLaCLI() {
        let traductor: CLI.Traductor = Pipeline.traducir
        _ = traductor
    }

    func testPreguntaConNumeroEnLetrasYPosesivo() throws {
        let r = traducir("¿Cuándo llegarán nuestras cinco naves?", bd: try bdCompleta()).registro
        XCTAssertEqual(r.normalizada, "¿cuando llegaran nuestras 5 naves?")
        XCTAssertEqual(r.kethari, "kom pai anir kumesh vinime ka")
        XCTAssertEqual(r.ozh, "venu ʔasur mar ulo gor ʔenka wem")
        XCTAssertTrue(r.validaK)
        XCTAssertTrue(r.validaO)
        XCTAssertNil(r.motivo)
    }

    func testSinTildesNiSignosDaLoMismo() throws {
        let r = traducir("CUANDO LLEGARAN NUESTRAS CINCO NAVES", bd: try bdCompleta()).registro
        XCTAssertEqual(r.kethari, "kom pai anir kumesh vinime ka")
        XCTAssertEqual(r.ozh, "venu ʔasur mar ulo gor ʔenka wem")
    }

    func testDeclarativaConNumero() throws {
        let r = traducir("Quince naves llegaron.", bd: try bdCompleta()).registro
        XCTAssertEqual(r.kethari, "ra-sel kumesh vinok")
        XCTAssertEqual(r.ozh, "ʔoka sur zi ois-ulo gor")
    }

    func testCorrigeAntesDeTraducir() throws {
        let r = traducir("Ellos visitaron nuestro mumdo", bd: try bdCompleta()).registro
        XCTAssertEqual(r.correcciones, [Correccion(original: "mumdo", corregida: "mundo", distancia: 1)])
        XCTAssertEqual(r.kethari, "iresh anir vael dunok")
        XCTAssertEqual(r.ozh, "ʔoka kesh zi oruvi thüm ʔenka")
    }

    // MARK: - Siempre hay respuesta (condición 1)

    /// B6 (informe de seguridad 2): "navës" se traducía como "naves" sin avisar.
    func testDieresisFueraDeLaUNoSeTraduceEnSilencio() throws {
        let r = traducir("las navës llegan", bd: try bdCompleta()).registro
        XCTAssertNil(r.kethari)
        XCTAssertNil(r.ozh)
        XCTAssertEqual(r.motivo, "error léxico: columna 8: carácter no válido 'ë'")
        // La ü sí es del español: no es un error léxico (pingüino no está en el manual).
        let u = traducir("PINGÜINO", bd: try bdCompleta()).registro.motivo ?? ""
        XCTAssertFalse(u.contains("léxico"), u)
    }

    func testErrorLexicoSeRegistraConSuColumna() throws {
        let (r, traza) = traducir("¿Llegan naves$?", bd: try bdCompleta())
        XCTAssertNil(r.kethari)
        XCTAssertNil(r.ozh)
        XCTAssertEqual(r.motivo, "error léxico: columna 14: carácter no válido '$'")
        XCTAssertEqual(traza.fases.last?.nombre, Pipeline.Fase.lexico)
    }

    func testErrorSintacticoSeRegistraConSuColumna() throws {
        let r = traducir("xyzqw llegan", bd: try bdCompleta()).registro
        XCTAssertNil(r.kethari)
        XCTAssertTrue(r.motivo?.hasPrefix("error sintáctico: columna 1:") == true, r.motivo ?? "")
    }

    /// Informe de seguridad A1: "1,5 naves" se transmitía como 15, "3.14" como 314 y "-5" como 5.
    func testDecimalesYNegativosNoSeTransmitenComoOtraCantidad() throws {
        let bd = try bdCompleta()
        for (pregunta, columna) in [
            ("Llegaron 1,5 naves", 11), ("-5 naves llegan", 1), ("3.14 naves llegan", 2),
            ("5% naves llegan", 2), ("5- naves llegan", 2),  // segundo informe
        ] {
            let r = traducir(pregunta, bd: bd).registro
            XCTAssertNil(r.kethari, pregunta)
            XCTAssertNil(r.ozh, pregunta)
            XCTAssertTrue(r.motivo?.hasPrefix("error léxico: columna \(columna):") == true, "\(pregunta): \(r.motivo ?? "")")
        }
        XCTAssertEqual(traducir("Llegaron 2.015 naves", bd: bd).registro.kethari, "ti-sel-ti-pai-pai kumesh vinok")
    }

    /// Informe de seguridad C1: entradas muy largas colgaban el traductor y la pregunta no
    /// quedaba registrada. Ahora se responde enseguida con el motivo.
    func testPreguntaDemasiadoLargaRespondeEnseguida() throws {
        let bd = try bdCompleta()
        let inicio = Date()
        let (r, traza) = traducir(Array(repeating: "naves", count: 5_000).joined(separator: " "), bd: bd)
        XCTAssertLessThan(Date().timeIntervalSince(inicio), 5)
        XCTAssertNil(r.kethari)
        XCTAssertEqual(r.motivo, "pregunta demasiado larga (5000 palabras; máximo 40)")
        XCTAssertEqual(traza.fases.last?.nombre, Pipeline.Fase.limite)
    }

    func testPalabraDemasiadoLargaRespondeEnseguida() throws {
        let bd = try bdCompleta()
        let inicio = Date()
        let (r, traza) = traducir(String(repeating: "a", count: 2_000) + " llegan", bd: bd)
        XCTAssertLessThan(Date().timeIntervalSince(inicio), 5)
        XCTAssertNil(r.kethari)
        XCTAssertEqual(r.motivo, "palabra demasiado larga (2000 letras; máximo 30) en la columna 1")
        XCTAssertEqual(traza.fases.last?.nombre, Pipeline.Fase.limite, "segundo informe, N7")
    }

    /// Segundo informe, N6: el límite contaba espacios; 80 palabras unidas por comas pasaban.
    func testElLimiteCuentaPalabrasRealesNoEspacios() throws {
        let r = traducir(Array(repeating: "naves", count: 80).joined(separator: ","), bd: try bdCompleta()).registro
        XCTAssertNil(r.kethari)
        XCTAssertEqual(r.motivo, "pregunta demasiado larga (80 palabras; máximo 40)")
    }

    /// Segundo informe, N9: las raíces irregulares aceptaban formas inventadas ("dicimos").
    /// Y el resto de M3: "compran" se corregía a "comeran", una forma sin traducción.
    func testNoSeAceptanNiSeCorrigenFormasInventadas() throws {
        let bd = try bdCompleta()
        for (pregunta, palabra) in [("Nosotros dicimos paz", "dicimos"), ("Ellos tienemos paz", "tienemos"),
                                    ("Las naves compran agua", "compran")] {
            let r = traducir(pregunta, bd: bd).registro
            XCTAssertTrue(r.correcciones.isEmpty, "\(pregunta): \(r.correcciones)")
            XCTAssertNil(r.kethari, pregunta)
            XCTAssertTrue(r.motivo?.contains("palabra desconocida '\(palabra)'") == true, "\(pregunta): \(r.motivo ?? "")")
        }
        // Las formas reales siguen reconociéndose y no se transmiten porque no tienen traducción.
        for (pregunta, verbo) in [("Ellos dicen paz", "decir"), ("Ellos tuvieron paz", "tener")] {
            let r = traducir(pregunta, bd: bd).registro
            XCTAssertNil(r.kethari, pregunta)
            XCTAssertTrue(r.motivo?.contains(verbo) == true, "\(pregunta): \(r.motivo ?? "")")
        }
    }

    /// Informe de seguridad M3: el corrector cambiaba palabras reales que el manual no
    /// traduce ("llevan" → "llegan") y se transmitía otro mensaje. Ahora se reconocen y
    /// la pregunta no sale, con un motivo que dice qué palabra no tiene traducción.
    func testPalabrasRealesSinTraduccionNoSeCambianPorOtras() throws {
        let bd = try bdCompleta()

        let llevan = traducir("Las naves no llevan agua", bd: bd).registro
        XCTAssertTrue(llevan.correcciones.isEmpty, "\(llevan.correcciones)")
        XCTAssertNil(llevan.kethari)
        XCTAssertNil(llevan.ozh)
        XCTAssertTrue(llevan.motivo?.contains("llevar") == true, llevan.motivo ?? "")

        let tienen = traducir("¿Tienen agua?", bd: bd).registro
        XCTAssertTrue(tienen.correcciones.isEmpty, "\(tienen.correcciones)")
        XCTAssertNil(tienen.kethari)
        XCTAssertTrue(tienen.motivo?.contains("tener") == true, tienen.motivo ?? "")

        // Antes "del" se corregía a "el". Ahora no se toca y la frase no se transmite.
        let del = traducir("Las naves de la estrella del planeta llegan", bd: bd).registro
        XCTAssertTrue(del.correcciones.isEmpty, "\(del.correcciones)")
        XCTAssertNil(del.kethari)
        XCTAssertNil(del.ozh)
        XCTAssertTrue(del.motivo?.contains("palabra desconocida") == true, del.motivo ?? "")
    }

    func testLosErroresDeEscrituraSeSiguenCorrigiendo() throws {
        let bd = try bdCompleta()
        XCTAssertEqual(traducir("¿Cuándo llegarán nuestras cinco nabes?", bd: bd).registro.correcciones,
                       [Correccion(original: "nabes", corregida: "naves", distancia: 1)])
        XCTAssertEqual(traducir("NO QUREMOS AGUA", bd: bd).registro.kethari, "anir dahl nuthal")
    }

    // MARK: - No se inventa nada (condición 3)

    func testPalabraSinRespaldoNoSeTransmite() throws {
        let bd = try bdCompleta()
        _ = try bd.cargar(archivo: archivoDatos("senales_semana2.txt"))  // teka deja de ser "tierra"

        let r = traducir("queremos tierra", bd: bd).registro
        XCTAssertNil(r.kethari, "Kethari ya no tiene palabra para 'tierra'")
        XCTAssertFalse(r.validaK)
        XCTAssertTrue(r.motivo?.contains("Kethari") == true, r.motivo ?? "")
        XCTAssertTrue(r.motivo?.contains("tierra") == true, r.motivo ?? "")
        XCTAssertNotNil(r.ozh, "en Ozh 'tierra' sigue siendo 'mak'")
        XCTAssertTrue(r.validaO)
    }

    // MARK: - No sale lo que no se puede volver a leer (condición 2)

    /// "¿Quién llegó?" da en Ozh `ʔoka ʔasur mar wis`, que vale porque la regla
    /// `interrogativo_sujeto` dice que "wis" es el sujeto. Si el manual retira esa regla,
    /// el validador la rechaza (falta un sintagma después de la partícula) aunque el
    /// generador no cambie: esa frase no se guarda como traducción, la lengua queda
    /// vacía, el motivo dice por qué y el intento solo queda en la traza. Kethari sí sale.
    func testLoQueElValidadorRechazaNoSeGuardaComoTraduccion() throws {
        let bd = try bdCompleta()
        XCTAssertTrue(try bd.insertarRegla(lengua: .ozh, clave: "interrogativo_sujeto", valor: "", cargaId: nil))
        let (r, traza) = traducir("¿Quién llegó?", bd: bd)
        XCTAssertEqual(r.kethari, "sem vinok ka")
        XCTAssertTrue(r.validaK)

        XCTAssertNil(r.ozh, "una frase rechazada no se transmite")
        XCTAssertFalse(r.validaO)
        XCTAssertTrue(r.motivo?.contains("Ozh rechazada por el validador") == true, r.motivo ?? "")
        XCTAssertTrue(r.motivo?.contains("ʔoka ʔasur mar wis") == true, "el motivo dice qué se rechazó: \(r.motivo ?? "")")
        let ozh = traza.fases.first { $0.nombre == Pipeline.Fase.ozh }
        XCTAssertEqual(ozh?.salida, "ʔoka ʔasur mar wis", "el intento queda en la traza")
    }

    /// Informe de seguridad 3, R1: estas preguntas dejaron de salir en Kethari porque el
    /// validador no leía bien el posesivo del sujeto cuando además hay objeto.
    func testPosesivoEnElSujetoConObjetoSaleEnKethari() throws {
        let bd = try bdCompleta()
        for pregunta in [
            "Sus naves quieren un mensaje", "Mis naves esperan la paz",
            "Tu nave envió un mensaje", "Nuestras naves vieron su planeta",
        ] {
            let r = traducir(pregunta, bd: bd).registro
            XCTAssertNotNil(r.kethari, "\(pregunta): \(r.motivo ?? "")")
            XCTAssertTrue(r.validaK, pregunta)
        }
    }

    // MARK: - Traza

    func testTrazaTieneTodasLasFasesEnOrden() throws {
        let traza = traducir("¿Cuándo llegarán nuestras cinco naves?", bd: try bdCompleta()).traza
        XCTAssertEqual(traza.fases.map(\.nombre), [
            "normalizacion", "lexico", "correccion",
            "morfologia", "clasificacion", "sintaxis", "arbol",
            "kethari", "ozh", "validacion", "retrotraduccion",
        ])
        let salida = Dictionary(uniqueKeysWithValues: traza.fases.map { ($0.nombre, $0.salida) })
        XCTAssertEqual(salida["normalizacion"], "¿cuando llegaran nuestras 5 naves?")
        XCTAssertEqual(salida["correccion"], "sin cambios")
        XCTAssertTrue(salida["validacion"]?.hasPrefix("kethari: válida") == true, salida["validacion"] ?? "")
        XCTAssertTrue(salida["retrotraduccion"]?.contains("K: ¿cuándo") == true, salida["retrotraduccion"] ?? "")
    }

    func testDesdeLaCLI() throws {
        let bd = try bdCompleta()
        let cli = CLI(
            bd: bd, traductor: Pipeline.traducir, raizDatos: try raizRepo().appendingPathComponent("data"),
            zonaHoraria: TimeZone(identifier: "UTC")!
        )
        let salida = cli.ejecutar(["traducir", "quince naves llegaron", "--traza"])
        XCTAssertTrue(salida.contains("[entrada] quince naves llegaron"), salida)
        XCTAssertTrue(salida.contains("[normalizacion] 15 naves llegaron"), salida)
        XCTAssertTrue(salida.contains("Kethari: ra-sel kumesh vinok   [válida]"), salida)
        XCTAssertTrue(salida.contains("Ozh:     ʔoka sur zi ois-ulo gor   [válida]"), salida)
        XCTAssertTrue(salida.contains("Registrada como #1"), salida)
        XCTAssertTrue(cli.ejecutar(["historial"]).contains("quince naves llegaron"))
    }
}
