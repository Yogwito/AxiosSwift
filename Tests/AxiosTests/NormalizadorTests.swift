import XCTest
@testable import AxiosCore

final class NormalizadorTests: XCTestCase {
    private let normalizador = Normalizador()

    private func texto(_ entrada: String) -> String {
        normalizador.normalizar(entrada).texto
    }

    /// En español la diéresis solo va sobre la u ("pingüino"). Sobre otra letra no es
    /// una tilde que se pueda quitar: "navës" no se convierte en "naves" sin avisar
    /// (informe de seguridad 2, B6): la conserva para que el analizador léxico la rechace.
    func testDieresisSoloSeQuitaDeLaU() {
        XCTAssertEqual(texto("pingüino"), "pinguino")
        XCTAssertEqual(texto("PINGÜINO"), "pinguino")
        XCTAssertEqual(texto("navës"), "navës")
        XCTAssertEqual(texto("NAVËS"), "navës")
        XCTAssertEqual(texto("ïr"), "ïr")
    }

    func testPasaAMinusculas() {
        XCTAssertEqual(texto("QUEREMOS Paz"), "queremos paz")
    }

    func testQuitaLasTildes() {
        XCTAssertEqual(texto("¿Cuándo vendrán?"), "¿cuando vendran?")
        XCTAssertEqual(texto("ÉL envió un MENSAJE"), "el envio un mensaje")
    }

    func testConservaLaEnie() {
        XCTAssertEqual(texto("AÑO año"), "año año", "sin la ñ, 'año' se confundiría con otra palabra")
    }

    func testQuitaLaDieresis() {
        XCTAssertEqual(texto("pingüino"), "pinguino")
    }

    func testTildeSueltaDeOtroTecladoSeQuita() {
        XCTAssertEqual(texto("cu´ando lleg`an"), "cuando llegan", "la tilde suelta no separa la palabra")
    }

    func testSignosDePreguntaSeConservan() {
        XCTAssertEqual(texto("¿llegan?"), "¿llegan?")
        XCTAssertEqual(texto("cuando llegan"), "cuando llegan", "sin signos también vale")
    }

    func testSignosDePreguntaRepetidosSeReducenAUno() {
        XCTAssertEqual(texto("¿¿llegan???"), "¿llegan?")
    }

    func testOtraPuntuacionSeparaPalabras() {
        XCTAssertEqual(texto("¡Queremos paz!"), "queremos paz")
        XCTAssertEqual(texto("naves,llegan."), "naves llegan")
        XCTAssertEqual(texto("paz... (ya)"), "paz ya")
    }

    func testPuntoDeMilesEntreCifrasSeQuitaSinSeparar() {
        XCTAssertEqual(texto("9.999 naves"), "9999 naves")
        XCTAssertEqual(texto("llegaron 15."), "llegaron 15")
    }

    func testSoloUnPuntoConTresCifrasDetrasEsSeparadorDeMiles() {
        XCTAssertEqual(texto("2.015 naves"), "2015 naves")
        XCTAssertEqual(texto("9.999.999"), "9999999")
    }

    func testDecimalesRangosYHorasNoSeConviertenEnOtraCantidad() {
        // Se dejan los signos: el analizador léxico los rechaza con su columna.
        XCTAssertEqual(texto("1,5 naves"), "1,5 naves")
        XCTAssertEqual(texto("3.14 naves"), "3.14 naves")
        XCTAssertEqual(texto("1.5000 naves"), "1.5000 naves", "cuatro cifras detrás no son miles")
        XCTAssertEqual(texto("3-4 ciclos"), "3-4 ciclos")
        XCTAssertEqual(texto("a las 15:30"), "a las 15:30")
    }

    func testElGuionDelanteDeUnNumeroSeConserva() {
        XCTAssertEqual(texto("-5 naves"), "-5 naves")
        XCTAssertEqual(texto("llegan -5"), "llegan -5")
        XCTAssertEqual(texto("nave-planeta"), "nave planeta", "entre letras sigue separando")
    }

    /// Segundo informe, A1: "5% naves" y "5- naves" se transmitían como 5 naves.
    func testSignosPegadosAUnNumeroSeConservan() {
        XCTAssertEqual(texto("5% naves"), "5% naves")
        XCTAssertEqual(texto("5- naves"), "5- naves")
        XCTAssertEqual(texto("5/ naves"), "5/ naves")
        XCTAssertEqual(texto("%5 naves"), "%5 naves")
    }

    func testLaPuntuacionDeLaFraseAlrededorDeUnNumeroSigueSeparando() {
        XCTAssertEqual(texto("llegaron 15."), "llegaron 15")
        XCTAssertEqual(texto("llegaron 15, ya"), "llegaron 15 ya")
        XCTAssertEqual(texto("(15) naves"), "15 naves")
        XCTAssertEqual(texto("¡15 naves!"), "15 naves")
        XCTAssertEqual(texto("«15» naves"), "15 naves")
    }

    func testSimbolosQueNoSonPuntuacionSeConservan() {
        XCTAssertEqual(texto("nave$"), "nave$", "el analizador léxico decide si es un error")
    }

    func testColapsaYRecortaEspacios() {
        XCTAssertEqual(texto("  cuando \t llegan \n "), "cuando llegan")
    }

    func testEntradaVacia() {
        XCTAssertEqual(texto(""), "")
        XCTAssertEqual(texto("   "), "")
        XCTAssertEqual(texto("¡!."), "")
    }

    func testCadaCaracterConservaSuColumnaOriginal() {
        let r = normalizador.normalizar("¿CUÁNDO   llegan?")
        XCTAssertEqual(r.texto, "¿cuando llegan?")
        XCTAssertEqual(r.columnas.count, r.texto.count)
        XCTAssertEqual(r.columnaOriginal(1), 1, "¿")
        XCTAssertEqual(r.columnaOriginal(4), 4, "a de cuándo")
        XCTAssertEqual(r.columnaOriginal(9), 11, "la l de llegan, después de tres espacios")
        XCTAssertEqual(r.columnaOriginal(15), 17, "?")
    }

    func testColumnaMasAllaDelFinalEsLaQueSigueAlOriginal() {
        let r = normalizador.normalizar("¿CUÁNDO   llegan?")
        XCTAssertEqual(r.columnaOriginal(16), 18)
        XCTAssertEqual(normalizador.normalizar("").columnaOriginal(1), 1)
    }

    func testColumnasConPuntuacionQuitada() {
        let r = normalizador.normalizar("¡nave!")
        XCTAssertEqual(r.texto, "nave")
        XCTAssertEqual(r.columnaOriginal(1), 2, "la n estaba detrás del ¡")
    }
}
