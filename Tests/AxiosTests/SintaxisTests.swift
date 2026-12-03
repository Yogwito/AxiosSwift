import XCTest
@testable import AxiosCore

/// Analizador sintáctico completo: de los tokens al árbol intermedio.
final class SintaxisTests: CasoSintaxis {
    // MARK: - Preguntas parciales y sujeto omitido (R5, R7)

    func testCuandoLlegan() throws {
        XCTAssertEqual(try arbol("¿ Cuándo llegan ?"), Oracion(
            tipo: .preguntaParcial(Interrogativo(lema: "cuando", funcion: .circunstancial)),
            sujeto: .omitido,
            verbo: verbo("llegar", 3, true, .presente)
        ))
    }

    func testCuandoLleganSinSignosEsPreguntaParcial() throws {
        XCTAssertEqual(try arbol("cuando llegan"), try arbol("¿ Cuándo llegan ?"))
        XCTAssertEqual(try arbol("Cuándo llegan ?"), try arbol("¿ Cuándo llegan ?"), "un solo signo también vale")
    }

    func testQueQuierenPreguntaPorElObjeto() throws {
        let o = try arbol("¿ Qué quieren ?")
        XCTAssertEqual(o.interrogativo, Interrogativo(lema: "que", funcion: .objeto))
        XCTAssertEqual(o.sujeto, .omitido)
        XCTAssertNil(o.objeto)
    }

    // MARK: - "qué" con verbo intransitivo (R5)

    /// Con un verbo intransitivo "qué" no puede ser el objeto: pregunta por el sujeto.
    /// Antes salía "¿qué llegó él?" (`kel ir vinok ka`), con un "él" que la pregunta no tiene.
    func testQueConVerboIntransitivoEsElSujeto() throws {
        XCTAssertEqual(try arbol("¿ Qué llegó ?"), Oracion(
            tipo: .preguntaParcial(Interrogativo(lema: "que", funcion: .sujeto)),
            sujeto: .interrogativo,
            verbo: verbo("llegar", 3, false, .pasado)
        ))
        XCTAssertEqual(try arbol("¿ Qué vino ?").sujeto, .interrogativo)
        XCTAssertEqual(try arbol("¿ Qué no llegó ?").sujeto, .interrogativo)
    }

    func testQueConFuturoDeIrAEsElSujeto() throws {
        let o = try arbol("¿ Qué va a llegar ?")
        XCTAssertEqual(o.interrogativo, Interrogativo(lema: "que", funcion: .sujeto))
        XCTAssertEqual(o.sujeto, .interrogativo)
        XCTAssertEqual(o.verbo, verbo("llegar", 3, false, .futuro, perifrastico: true))
    }

    /// "qué" sin nombre es singular: con el verbo en plural no hay lectura posible.
    func testQueConVerboIntransitivoEnPluralEsError() {
        XCTAssertEqual(
            error("¿ Qué llegaron ?"),
            ErrorSintactico(motivo: "'qué' sin nombre pide el verbo en singular: 'llegaron'", linea: 1, columna: 7)
        )
        XCTAssertEqual(error("¿ Qué llegamos ?")?.columna, 7)
    }

    /// Si la frase ya tiene sujeto, "qué" sigue siendo objeto (límite conocido, bitácora).
    func testQueConSujetoExplicitoSigueSiendoObjeto() throws {
        let o = try arbol("¿ Qué llegó él ?")
        XCTAssertEqual(o.interrogativo?.funcion, .objeto)
        XCTAssertEqual(o.sujeto, .explicito(pronombre("el", 3, false)))
    }

    /// "hablar" admite objeto (tr=ambitransitivo): "¿Qué habla?" pregunta por lo que dice.
    func testQueConHablarSigueSiendoObjeto() throws {
        let o = try arbol("¿ Qué habla ?")
        XCTAssertEqual(o.interrogativo, Interrogativo(lema: "que", funcion: .objeto))
        XCTAssertEqual(o.sujeto, .omitido)
    }

    func testQueConVerboTransitivoSigueSiendoObjeto() throws {
        let o = try arbol("¿ Qué enviaron ?")
        XCTAssertEqual(o.interrogativo?.funcion, .objeto)
        XCTAssertEqual(o.sujeto, .omitido)
    }

    /// Con "hablar" ambitransitivo el sujeto se sigue eligiendo por concordancia, como
    /// con los intransitivos: "las naves" es el sujeto, no un objeto con sujeto omitido.
    func testHablarEligeElSujetoPorConcordancia() throws {
        XCTAssertEqual(try arbol("¿ Hablan las naves ?").sujeto, .explicito(nombre("nave", plural: true)))
    }

    // MARK: - Objeto con verbo intransitivo (R4)

    /// Un verbo intransitivo no lleva objeto: el sintagma que sobra es un error con su
    /// columna (antes "Las naves no llegan agua" se traducía como `kumesh dahl nuvin`).
    func testVerboIntransitivoNoLlevaObjeto() {
        XCTAssertEqual(
            error("Las naves no llegan agua"),
            ErrorSintactico(motivo: "el verbo 'llegan' no lleva objeto: sobra 'agua'", linea: 1, columna: 21)
        )
    }

    /// El sintagma sobrante se muestra entero, no solo su primera palabra.
    func testElErrorMuestraElSintagmaEntero() {
        XCTAssertEqual(
            error("Llegan las naves un mensaje"),
            ErrorSintactico(motivo: "el verbo 'Llegan' no lleva objeto: sobra 'un mensaje'", linea: 1, columna: 18)
        )
    }

    /// En "ir a + infinitivo" el verbo que no lleva objeto es el infinitivo.
    func testConIrANombraAlInfinitivo() {
        XCTAssertEqual(
            error("Van a llegar las naves la paz"),
            ErrorSintactico(motivo: "el verbo 'llegar' no lleva objeto: sobra 'la paz'", linea: 1, columna: 24)
        )
    }

    /// Los demás siguen igual: ambitransitivo (hablar), copulativo (ser, estar), un lema
    /// copulativo entre varios ("fue": ser o ir) y el sujeto detrás de un intransitivo.
    func testLosDemasVerbosSiguenAdmitiendoLoMismo() throws {
        XCTAssertEqual(try arbol("Ustedes hablan un mensaje").objeto, nombre("mensaje"))
        XCTAssertEqual(try arbol("¿ Es él una criatura ?").objeto, nombre("criatura"))
        XCTAssertEqual(try arbol("Ellos fueron criaturas").objeto, nombre("criatura", plural: true))
        XCTAssertEqual(try arbol("Llegarán 15 naves").sujeto, .explicito(nombre("nave", plural: true, cantidad: 15)))
        XCTAssertNil(try arbol("Llegan las naves").objeto)
    }

    /// Límite conocido (bitácora): un interrogativo de objeto con verbo intransitivo no
    /// se rechaza ("¿A quién llegan ustedes?").
    func testInterrogativoDeObjetoQuedaFueraDeLaRegla() throws {
        XCTAssertEqual(try arbol("¿ A quién llegan ustedes ?").interrogativo?.funcion, .objeto)
    }

    func testDondeEstan() throws {
        let o = try arbol("¿ Dónde están ?")
        XCTAssertEqual(o.interrogativo, Interrogativo(lema: "donde", funcion: .circunstancial))
        XCTAssertEqual(o.verbo, verbo("estar", 3, true, .presente))
    }

    func testCuantasNavesLlegaronPreguntaPorElSujeto() throws {
        XCTAssertEqual(try arbol("¿ Cuántas naves llegaron ?"), Oracion(
            tipo: .preguntaParcial(Interrogativo(lema: "cuantos", funcion: .sujeto)),
            sujeto: .explicito(nombre("nave", plural: true)),
            verbo: verbo("llegar", 3, true, .pasado)
        ))
    }

    func testCuantosCiclosEsperaranUstedesPreguntaPorElObjeto() throws {
        let o = try arbol("¿ Cuántos ciclos esperarán ustedes ?")
        XCTAssertEqual(o.interrogativo?.funcion, .objeto)
        XCTAssertEqual(o.sujeto, .explicito(pronombre("ustedes", 2, true)))
        XCTAssertEqual(o.objeto, nombre("ciclo", plural: true))
    }

    func testQuienEsSujetoYElMensajeEsObjeto() throws {
        XCTAssertEqual(try arbol("¿ Quién envió el mensaje ?"), Oracion(
            tipo: .preguntaParcial(Interrogativo(lema: "quien", funcion: .sujeto)),
            sujeto: .interrogativo,
            verbo: verbo("enviar", 3, false, .pasado),
            objeto: nombre("mensaje")
        ))
    }

    func testAQuienEsObjeto() throws {
        let o = try arbol("¿ A quién escuchan ustedes ?")
        XCTAssertEqual(o.interrogativo, Interrogativo(lema: "quien", funcion: .objeto))
        XCTAssertEqual(o.sujeto, .explicito(pronombre("ustedes", 2, true)))
    }

    // MARK: - Verbos transitivos (R4, rasgo tr de vocab_es)

    /// Caso de P4: "vieron" es transitivo y no hay otro objeto, así que "nuestras naves"
    /// es el objeto aunque concuerde con el verbo, y el sujeto queda omitido (ellos).
    func testVieronNuestrasNavesTieneSujetoOmitido() throws {
        XCTAssertEqual(try arbol("¿ Vieron nuestras naves ?"), Oracion(
            tipo: .preguntaSiNo,
            sujeto: .omitido,
            verbo: verbo("ver", 3, true, .pasado),
            objeto: nombre("nave", plural: true, poseedor: Pronombre(lema: "nosotros", persona: 1, plural: true))
        ))
    }

    /// Caso de P4: con verbo transitivo y sin otro objeto, "cuántas naves" pregunta por
    /// el objeto.
    func testCuantasNavesVieronPreguntaPorElObjeto() throws {
        XCTAssertEqual(try arbol("¿ Cuántas naves vieron ?"), Oracion(
            tipo: .preguntaParcial(Interrogativo(lema: "cuantos", funcion: .objeto)),
            sujeto: .omitido,
            verbo: verbo("ver", 3, true, .pasado),
            objeto: nombre("nave", plural: true)
        ))
    }

    /// Con dos sintagmas detrás de un transitivo, el que concuerda es el sujeto: el
    /// objeto ya lo cubre el otro.
    func testEnviaronLasNavesUnMensaje() throws {
        XCTAssertEqual(try arbol("Enviaron las naves un mensaje"), Oracion(
            tipo: .declarativa,
            sujeto: .explicito(nombre("nave", plural: true)),
            verbo: verbo("enviar", 3, true, .pasado),
            objeto: nombre("mensaje")
        ))
    }

    /// Un pronombre de detrás sigue siendo el sujeto antes que "cuántas naves".
    func testCuantasNavesVieronUstedes() throws {
        let o = try arbol("¿ Cuántas naves vieron ustedes ?")
        XCTAssertEqual(o.interrogativo, Interrogativo(lema: "cuantos", funcion: .objeto))
        XCTAssertEqual(o.sujeto, .explicito(pronombre("ustedes", 2, true)))
        XCTAssertEqual(o.objeto, nombre("nave", plural: true))
    }

    /// "esperar" es transitivo en vocab_es. Costo conocido (bitácora): "Esperan las
    /// naves" se lee como "(ellos) esperan las naves", no como "las naves esperan".
    func testEsperarEsTransitivo() throws {
        let o = try arbol("Esperan las naves")
        XCTAssertEqual(o.sujeto, .omitido)
        XCTAssertEqual(o.objeto, nombre("nave", plural: true))
    }

    // MARK: - Tipo de oración sin signos (R8)

    func testLlegaranQuinceNavesEsDeclarativa() throws {
        // Señal 3, voz Ozh: el decodificador dio "Llegarán quince naves." (afirmación).
        XCTAssertEqual(try arbol("Llegarán 15 naves"), Oracion(
            tipo: .declarativa,
            sujeto: .explicito(nombre("nave", plural: true, cantidad: 15)),
            verbo: verbo("llegar", 3, true, .futuro)
        ))
    }

    func testVienenUstedesSinSignosEsPreguntaSiNo() throws {
        let o = try arbol("vienen ustedes")
        XCTAssertEqual(o.tipo, .preguntaSiNo)
        XCTAssertEqual(o.sujeto, .explicito(pronombre("ustedes", 2, true)))
        XCTAssertEqual(try arbol("¿ Vienen ustedes ?"), o)
    }

    func testUstedesVienenEsDeclarativa() throws {
        XCTAssertEqual(try arbol("Ustedes vienen").tipo, .declarativa)
        XCTAssertEqual(try arbol("¿ Ustedes vienen ?").tipo, .preguntaSiNo, "con signos siempre es pregunta")
    }

    // MARK: - Concordancia y papeles (R3, R4, R6)

    func testQueremosPazTienePazDeObjeto() throws {
        XCTAssertEqual(try arbol("Queremos paz"), Oracion(
            tipo: .declarativa,
            sujeto: .omitido,
            verbo: verbo("querer", 1, true, .presente),
            objeto: nombre("paz")
        ))
    }

    func testUstedesConcuerdaEnTerceraYQuedaEnSegunda() throws {
        let o = try arbol("Ustedes no hablan")
        XCTAssertEqual(o.sujeto, .explicito(pronombre("ustedes", 2, true)), "en el árbol es 2.ª persona")
        XCTAssertEqual(o.verbo, verbo("hablar", 3, true, .presente, .negativa), "el verbo concuerda en 3.ª")
        XCTAssertEqual(error("Ustedes hablamos")?.columna, 9)
    }

    func testEnviamosSinContextoEsPresente() throws {
        XCTAssertEqual(try arbol("Enviamos mensajes").verbo.rasgos.tiempo, .presente)
    }

    func testConcordanciaEligeLaLecturaDelVerbo() throws {
        // "llego" sin tilde es "llego" (1.ª, presente) o "llegó" (3.ª, pasado).
        XCTAssertEqual(try arbol("Yo llego").verbo, verbo("llegar", 1, false, .presente))
        XCTAssertEqual(try arbol("Él llego").verbo, verbo("llegar", 3, false, .pasado))
        XCTAssertEqual(try arbol("llego").verbo, verbo("llegar", 3, false, .pasado), "sin sujeto, la primera: el pasado")
    }

    // Caso de P4: "¿Cuándo llegó?" pierde la tilde al normalizar y sin sujeto no hay nada
    // que decida; la 3.ª persona del pasado va primero en vocab_es.
    func testCuandoLlegoSinSujetoEsTerceraDelPasado() throws {
        let o = try arbol("¿ Cuándo llego ?")
        XCTAssertEqual(o.sujeto, .omitido)
        XCTAssertEqual(o.verbo, verbo("llegar", 3, false, .pasado))
    }

    func testErroresDeConcordanciaConSuColumna() {
        XCTAssertEqual(
            error("Nosotros vienen"),
            ErrorSintactico(motivo: "el sujeto 'Nosotros' no concuerda con el verbo 'vienen'", linea: 1, columna: 10)
        )
        XCTAssertEqual(error("¿ Cuándo ellos llego ?")?.columna, 16)
        XCTAssertEqual(error("Ellos llego")?.motivo, "el sujeto 'Ellos' no concuerda con el verbo 'llego'")
    }

    // MARK: - El / él (R12)

    func testElArticuloYElPronombreSeDistinguenPorContexto() throws {
        let o = try arbol("¿ Es él una criatura ?")
        XCTAssertEqual(o.tipo, .preguntaSiNo)
        XCTAssertEqual(o.sujeto, .explicito(pronombre("el", 3, false)))
        XCTAssertEqual(o.objeto, nombre("criatura"))

        let sinTildes = try arbol("es el una criatura")
        XCTAssertEqual(sinTildes.sujeto, o.sujeto, "sin tilde, 'el' antes de 'una' es el pronombre")

        let articulo = try arbol("El mensaje llegó")
        XCTAssertEqual(articulo.sujeto, .explicito(nombre("mensaje")))
    }

    // MARK: - Cantidades (R1)

    func testCantidadDeCuatroCifras() throws {
        XCTAssertEqual(try arbol("Esperaremos 9999 años").objeto, nombre("año", plural: true, cantidad: 9_999))
        XCTAssertEqual(AnalizadorSintactico.cantidadMaxima, 9_999)
    }

    func testCantidadMayorQueElMaximoEsError() {
        XCTAssertEqual(
            error("Esperaremos 10000 años"),
            ErrorSintactico(motivo: "la cantidad 10000 pasa del máximo de 9999", linea: 1, columna: 13)
        )
    }

    // MARK: - Tiempos, negación, "ir a" y posesivos (R9, R10, R11)

    func testVendranYEnviaron() throws {
        XCTAssertEqual(try arbol("¿ Cuándo vendrán ?").verbo, verbo("venir", 3, true, .futuro))
        XCTAssertEqual(try arbol("Ellos enviaron mensajes").verbo, verbo("enviar", 3, true, .pasado))
    }

    func testVanALlegarEsFuturoPerifrastico() throws {
        XCTAssertEqual(try arbol("Van a llegar"), Oracion(
            tipo: .declarativa,
            sujeto: .omitido,
            verbo: verbo("llegar", 3, true, .futuro, perifrastico: true)
        ))
        XCTAssertEqual(
            try arbol("¿ Cuándo no van a llegar ellos ?").verbo,
            verbo("llegar", 3, true, .futuro, .negativa, perifrastico: true)
        )
    }

    func testIrEnPasadoConASobra() {
        XCTAssertEqual(error("Fueron a ver")?.columna, 8, "\"fueron a ver\" no es un futuro")
    }

    func testPosesivos() throws {
        let o = try arbol("Ellos visitaron nuestro mundo")
        XCTAssertEqual(o.objeto, nombre("mundo", poseedor: Pronombre(lema: "nosotros", persona: 1, plural: true)))
        let su = try arbol("Queremos su planeta")
        XCTAssertEqual(su.objeto?.poseedor, Pronombre(lema: "ustedes", persona: 2, plural: true))
    }

    // MARK: - Errores

    func testPalabraDesconocidaConSuColumna() {
        XCTAssertEqual(
            error("¿ Cuándo xyz ?"),
            ErrorSintactico(motivo: "palabra desconocida 'xyz'", linea: 1, columna: 10)
        )
    }

    func testSinVerboEsError() {
        XCTAssertEqual(error("nave paz")?.motivo, "se esperaba un verbo y llegó 'paz'")
        XCTAssertEqual(error("")?.motivo, "se esperaba un verbo y llegó el final de la frase")
    }

    func testSobraUnSintagma() {
        XCTAssertEqual(
            error("Ellos quieren paz naves"),
            ErrorSintactico(motivo: "sobra 'naves': la oración ya tiene objeto", linea: 1, columna: 19)
        )
        XCTAssertEqual(error("Queremos paz ?  ¿")?.columna, 17)
    }
}
