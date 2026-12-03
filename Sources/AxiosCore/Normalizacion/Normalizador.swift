// Normalizador (P1): minúsculas, sin tildes (salvo la ñ), solo ¿ ? como signos,
// un espacio entre palabras y números en letras a cifras. Guarda la columna
// original de cada carácter.

import Foundation

/// Texto normalizado y la columna original (desde 1) de cada carácter.
public struct TextoNormalizado: Equatable {
    public var texto: String
    public var columnas: [Int]
    public var longitudOriginal: Int

    public init(texto: String, columnas: [Int], longitudOriginal: Int) {
        self.texto = texto
        self.columnas = columnas
        self.longitudOriginal = longitudOriginal
    }

    /// Columna original de una columna del texto normalizado.
    /// Fuera del texto devuelve la que sigue al final del original.
    public func columnaOriginal(_ columna: Int) -> Int {
        guard columna >= 1, columna <= columnas.count else { return longitudOriginal + 1 }
        return columnas[columna - 1]
    }
}

public struct Normalizador {
    /// Con léxico también convierte los números en letras ("quince" → "15").
    let lexicon: Lexicon?

    public init(lexicon: Lexicon? = nil) {
        self.lexicon = lexicon
    }

    public func normalizar(_ entrada: String) -> TextoNormalizado {
        let limpio = limpiar(entrada)
        guard let lexicon else { return limpio }
        return NumerosEnLetras(lexicon: lexicon).convertir(limpio)
    }

    /// Minúsculas, tildes, signos y espacios.
    func limpiar(_ entrada: String) -> TextoNormalizado {
        let original = Array(entrada)
        var salida: [Character] = []
        var columnas: [Int] = []
        var separadorPendiente: Int?  // columna del espacio que falta escribir

        func escribir(_ c: Character, columna: Int) {
            if let separador = separadorPendiente, !salida.isEmpty {
                salida.append(" ")
                columnas.append(separador)
            }
            separadorPendiente = nil
            salida.append(c)
            columnas.append(columna)
        }

        func separar(columna: Int) {
            if separadorPendiente == nil {
                separadorPendiente = columna
            }
        }

        for (i, c) in original.enumerated() {
            let columna = i + 1
            if c.isWhitespace {
                separar(columna: columna)
            } else if Normalizador.esSignoDePregunta(c) {
                // "??" cuenta como uno
                if salida.last == c && separadorPendiente == nil { continue }
                escribir(c, columna: columna)
            } else if Normalizador.esTildeSuelta(c) {
                continue  // "cu´ando" → "cuando"
            } else if c.isPunctuation {
                if Normalizador.esSeparadorDeMiles(original, i) {
                    continue  // "9.999" → "9999"
                } else if Normalizador.tocaUnNumero(original, i) {
                    // "1,5", "3.14", "3-4", "15:30", "-5": no se adivina qué cantidad es.
                    // Se deja el signo y el analizador léxico lo rechaza con su columna.
                    escribir(c, columna: columna)
                } else {
                    separar(columna: columna)
                }
            } else {
                // Los símbolos como "$" se dejan: los rechaza el analizador léxico
                for plegado in Normalizador.plegar(c) {
                    escribir(plegado, columna: columna)
                }
            }
        }

        return TextoNormalizado(texto: String(salida), columnas: columnas, longitudOriginal: original.count)
    }

    /// Un punto entre cifras con exactamente tres cifras detrás: "9.999", "2.015", "9.999.999".
    static func esSeparadorDeMiles(_ texto: [Character], _ i: Int) -> Bool {
        guard texto[i] == ".", i > 0, texto[i - 1].isNumber, i + 3 < texto.count else { return false }
        let grupo = texto[(i + 1)...(i + 3)]
        let despues = i + 4 < texto.count ? texto[i + 4] : nil
        return grupo.allSatisfy(\.isNumber) && !(despues?.isNumber ?? false)
    }

    /// Puntuación de la frase que puede ir justo detrás de un número: "llegaron 15.", "(15)".
    static let cierraUnNumero: Set<Character> = [".", ",", ";", ":", "!", ")", "»", "\"", "'", "…"]
    /// Puntuación de la frase que puede ir justo delante de un número: "(15", "¡15", "«15".
    static let abreUnNumero: Set<Character> = ["(", "«", "\"", "'", "¡"]

    /// Un signo pegado a una cifra que no es puntuación normal de la frase: "1,5", "3-4",
    /// "-5", "5%", "5-". Esos se dejan para que el analizador léxico los rechace.
    static func tocaUnNumero(_ texto: [Character], _ i: Int) -> Bool {
        let c = texto[i]
        let anterior = i > 0 ? texto[i - 1] : nil
        let siguiente = i + 1 < texto.count ? texto[i + 1] : nil
        let cifraAntes = anterior?.isNumber ?? false
        let cifraDespues = siguiente?.isNumber ?? false
        guard cifraAntes || cifraDespues else { return false }
        if cifraAntes && cifraDespues { return true }
        // Separado del resto por un espacio, otro signo o el borde del texto
        func borde(_ x: Character?) -> Bool { x.map { $0.isWhitespace || $0.isPunctuation } ?? true }
        if cifraAntes {
            return !(cierraUnNumero.contains(c) && borde(siguiente))
        }
        return !(abreUnNumero.contains(c) && borde(anterior))
    }

    static func esSignoDePregunta(_ c: Character) -> Bool {
        c == "¿" || c == "?"
    }

    /// Acento sin letra: ´ ` ¨ ^
    static func esTildeSuelta(_ c: Character) -> Bool {
        c.unicodeScalars.count == 1 && c.unicodeScalars.first?.properties.generalCategory == .modifierSymbol
    }

    /// Minúscula y sin tildes; la ñ se conserva. La diéresis solo se quita de la u, que es
    /// donde la usa el español ("pingüino"): sobre otra letra ("navës") se conserva para
    /// que el analizador léxico la rechace con su columna, en vez de cambiarla sin avisar
    /// (informe de seguridad 2, B6).
    static func plegar(_ c: Character) -> String {
        let minuscula = c.lowercased()
        if minuscula == "ñ" { return minuscula }
        let descompuesta = minuscula.decomposedStringWithCanonicalMapping
        if descompuesta.unicodeScalars.contains(dieresis) && descompuesta.unicodeScalars.first != "u" {
            return minuscula
        }
        return minuscula.folding(options: .diacriticInsensitive, locale: nil)
    }

    /// Diéresis combinante (U+0308).
    private static let dieresis: Unicode.Scalar = "\u{0308}"
}
