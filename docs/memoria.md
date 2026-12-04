# Memoria

## BNF

Gramática del español que reconoce el analizador sintáctico (P2). Se escribió para un
analizador descendente recursivo: cada no terminal es una función con el mismo nombre
(`entrada()`, `clausula()`, `sintInterrog()`, `nucleo()`, `sv()`, `verbo()`, `sn()`,
`determinante()`, `nominal()`). La salida es el árbol intermedio (ver "Árbol intermedio").

### Terminales

La gramática no contiene ninguna palabra del español. Cada terminal es una **categoría**
de token que resuelven los datos (léxico y `vocab_es`) o la morfología:

| Terminal | Un token lo es si… | Ejemplos |
|---|---|---|
| `SIGNO` | es un token `.interrogacion` | ¿ ? |
| `NUM` | es un token `.numero(n)` (el analizador léxico ya convirtió el número) | 15, 9999 |
| `FIN` | es el token `.fin` | |
| `INTERROG` | tiene categoría `interrogativo` en el léxico o en `vocab_es` | qué, cuándo, dónde, cuántas, quién |
| `PRON` | tiene categoría `pronombre` en `vocab_es` | yo, ustedes, ellos |
| `ART` | tiene categoría `articulo` en `vocab_es` | el, una, los |
| `POS` | tiene categoría `posesivo` en `vocab_es` | su, nuestro, mis |
| `NEG` | tiene categoría `negacion` en `vocab_es` | no |
| `PREP` | tiene categoría `preposicion` en `vocab_es` | a |
| `SUST` | `Morfologia.analizarSustantivo` le da alguna lectura | paz, naves |
| `VERBO` | `Morfologia.analizarVerbo` le da alguna lectura | llegan, vendrán, fue |
| `INF` | `Morfologia.infinitivo` lo reconoce | llegar, ir |
| `VERBO_PERIF` | es un `VERBO` cuyo lema y tiempo coinciden con una fila `perifrasis` de `vocab_es` (`ir\|a\|perifrasis\|t=presente`) | van, vamos |

Una palabra puede pertenecer a varios terminales (sin tildes "el" es `ART` y `PRON`); la
regla R12 dice cómo se elige.

### Gramática

```
<entrada>        ::= [SIGNO] <clausula> [SIGNO] FIN
<clausula>       ::= <sint-interrog> <nucleo>
                   | <nucleo>
<sint-interrog>  ::= [PREP] INTERROG [<nominal>]
<nucleo>         ::= [<sn>] <sv> [<sn>] [<sn>]
<sv>             ::= [NEG] <verbo>
<verbo>          ::= VERBO_PERIF PREP INF
                   | VERBO
<sn>             ::= PRON
                   | [<determinante>] [NUM] <nominal>
<determinante>   ::= ART | POS
<nominal>        ::= SUST
```

Cada alternativa se elige mirando el token siguiente (y, solo en R12, uno más): no hay
retroceso.

| No terminal | Qué reconoce | Ejemplos |
|---|---|---|
| `<entrada>` | La frase completa. Los signos son opcionales al principio y al final, así se aceptan preguntas sin signos | "¿Cuándo llegan?", "cuando llegan" |
| `<clausula>` | Una frase con o sin palabra interrogativa al principio | "¿Cuántas naves llegaron?", "Queremos paz" |
| `<sint-interrog>` | La palabra interrogativa, con "a" delante y un nombre detrás opcionales | "a quién", "cuántas naves" |
| `<nucleo>` | Como mucho un sintagma antes del verbo, el verbo y hasta dos después | S V O, V S, V O, V S O |
| `<sv>` | El verbo con negación opcional | "no vimos" |
| `<verbo>` | Un verbo conjugado o el futuro "ir a + infinitivo" | "enviaron", "van a llegar" |
| `<sn>` | Un pronombre, o un nombre con determinante y número opcionales | "ustedes", "su planeta", "quince naves" |
| `<determinante>` | Artículo o posesivo | "los", "nuestro" |
| `<nominal>` | Un sustantivo en singular o plural | "paz", "naves" |

### Reglas que no caben en la BNF

La BNF dice qué secuencias son posibles; estas reglas deciden la concordancia, qué
función tiene cada sintagma y cómo se llena el árbol.

- **R1. Cantidades.** `NUM` debe estar entre 0 y 9 999 (constante `cantidadMaxima` del
  analizador: es el alcance del proyecto, no una regla de la lengua). Si `NUM ≠ 1`, el
  nombre va en plural ("quince naves", "0 naves"); con 1, en singular.
- **R2. Determinante y nombre concuerdan en número**, según el rasgo `n` del artículo o
  del posesivo: "los nave" o "nuestros mundo" son errores.
- **R3. Sujeto antes del verbo.** Un `<sn>` delante del verbo es el sujeto y tiene que
  concordar con él en persona y número. Para comparar se usa el rasgo `pv` del pronombre
  si existe, y si no `p`: "ustedes" (`p=2`, `pv=3`) concuerda con "vienen" (3.ª plural) y
  en el árbol queda como 2.ª persona. Un sustantivo cuenta como 3.ª persona.
- **R4. Sintagmas detrás del verbo.** Si todavía no hay sujeto, el primero que concuerda
  con el verbo es el sujeto ("¿Vienen ustedes?"); el otro es el objeto ("Queremos paz":
  *paz* es 3.ª singular y no concuerda con 1.ª plural). Como mucho hay un objeto.
  Cuando también hay un interrogativo que puede ser sujeto, el orden para elegir el
  sujeto es: (1) el sintagma de delante; (2) un **pronombre** de detrás que concuerde;
  (3) el interrogativo (R5); (4) un **nombre** de detrás que concuerde. Así en
  "¿Cuántos ciclos esperarán ustedes?" el sujeto es *ustedes* (y "cuántos ciclos" el
  objeto), y en "¿Quién envió el mensaje?" es *quién* (y "el mensaje" el objeto).
  **Verbos transitivos.** La transitividad de cada verbo es un dato: el rasgo `tr` de
  su fila `transitividad` en `vocab_es` (`ver|ver|transitividad|tr=transitivo`). Con un
  verbo transitivo, los candidatos **nominales** de los pasos (3) y (4) ("cuántos" con
  nombre, o un nombre de detrás) solo son sujeto si el objeto ya está cubierto por otro
  sintagma de detrás o por un interrogativo de objeto; si no, son el objeto y el sujeto
  queda omitido. "¿Vieron nuestras naves?" → S: omitido (ellos) · O: nuestras naves;
  "Enviaron las naves un mensaje" → S: las naves · O: un mensaje. Los pronombres y los
  interrogativos sin nombre ("quién") no cambian. Los verbos intransitivos (llegar,
  venir, ir), ambitransitivos (hablar: admite objeto pero no lo exige) y copulativos
  (ser, estar) deciden solo por concordancia ("Llegarán
  15 naves", "¿Dónde están mis naves?"). Si una forma tiene varios lemas ("fue"), tienen
  que ser todos transitivos; un verbo sin fila cuenta como intransitivo. "esperar" está
  marcado como transitivo, así que "Esperan las naves" se lee "(ellos) esperan las naves".
  **Objeto con verbo intransitivo.** Un verbo con `tr=intransitivo` no lleva objeto: si
  sobra un sintagma detrás que no es el sujeto, es un error con la columna de ese
  sintagma, que se muestra entero ("Llegan las naves un mensaje" → "el verbo 'llegan' no
  lleva objeto: sobra 'un mensaje'"). En "ir a + infinitivo" se nombra el infinitivo. Con
  varios lemas ("fue": ser o ir) tienen que ser todos intransitivos. Los ambitransitivos
  ("Hablamos la paz") y los copulativos ("¿Es él una criatura?") sí admiten el sintagma.
  Límite conocido: un interrogativo de objeto no se rechaza ("¿A quién llegan ustedes?").
- **R5. Función del interrogativo**, según el rasgo `f` de `vocab_es`:
  `f=circunstancial` (cuándo, dónde) → circunstancial; `f=objeto` (qué) → objeto;
  `f=sujeto` (quién, cuántos) → sujeto si no hay otro sujeto, no lleva `PREP` delante y
  concuerda con el verbo, y si no, objeto. "¿Quién envió el mensaje?" → sujeto;
  "¿A quién escuchan ustedes?" → objeto; "¿Cuántas naves llegaron?" → sujeto;
  "¿Cuántas naves vieron?" → objeto, porque "ver" es transitivo y no hay otro objeto
  (R4). Para
  concordar, el interrogativo es 3.ª persona con el número de su nombre ("cuántas naves")
  o, si no lleva, el de su rasgo `n` (quién: singular). Con `f=objeto` y un nombre detrás,
  ese nombre es el objeto ("¿Cuántos ciclos…?"); los circunstanciales no llevan nombre.
  **"qué" con verbo intransitivo.** Un verbo con `tr=intransitivo` (llegar, venir, ir) no
  tiene objeto, así que "qué" solo puede ser el sujeto: "¿Qué llegó?" → sujeto
  interrogativo, sin reponer "él" (`kel vinok ka`). Vale cuando "qué" va solo (sin
  preposición ni nombre) y no hay ningún otro sintagma; "qué" sin nombre es singular, así
  que "¿Qué llegaron?" es un error con la columna del verbo ("'qué' sin nombre pide el verbo
  en singular"). "hablar" es `ambitransitivo`, así que "¿Qué habla?" sigue preguntando
  por el objeto. Límites conocidos: con un sujeto en la frase ("¿Qué llegó él?") "qué"
  sigue siendo objeto, y en Ozh "¿Qué llegó?" queda sin traducción, porque el validador
  solo acepta sin otro sujeto los interrogativos de `interrogativo_sujeto` (wis).
- **R6. Lecturas ambiguas de la morfología.** Primero se quedan las lecturas del verbo
  que concuerdan con el sujeto (explícito o interrogativo); si queda más de una, se usa la
  primera en el orden de los datos ("enviamos" → presente). Si ninguna concuerda, es un
  error de concordancia con su columna. Con los posesivos igual: "su" → primer candidato
  de `vocab_es`, que es *ustedes* (ver R11).
  Sin tildes "llego" es "llego" (1.ª del presente) o "llegó" (3.ª del pasado), y lo mismo
  "envio", "hablo", "escucho", "espero" y "visito": la fila de `-ó` va antes que la de
  `-o` en `vocab_es`, así que sin sujeto se lee la 3.ª persona del pasado ("¿Cuándo
  llegó?" → `kom ir vinok ka`). El costo: una afirmativa sin sujeto ni tilde en un verbo
  en -ar ("Espero su respuesta", "Escucho el mensaje") también sale en 3.ª del pasado;
  para decir "yo" hay que escribir el sujeto ("Yo espero su respuesta").
- **R7. Sujeto omitido.** Si al final no hay sujeto, el sujeto es `.omitido` y la persona
  y el número salen del verbo ("¿Cuándo llegan?" → 3.ª plural).
- **R8. Tipo de oración.** Con `<sint-interrog>`, pregunta parcial. Si no, pregunta de
  sí/no cuando hay algún `SIGNO` o cuando hay **inversión con pronombre**: el sujeto va
  detrás del verbo y es un `PRON` ("vienen ustedes"). Si no, declarativa: "llegarán quince
  naves" (señal 3, voz Ozh) tiene el sujeto detrás pero es un nombre, y es una afirmación.
- **R9. Futuro con "ir a".** `VERBO_PERIF PREP INF` da el verbo del infinitivo, con la
  persona y el número de "ir", tiempo `.futuro` y `perifrastico = true`. La construcción
  está en los datos (`ir|a|perifrasis|t=presente`: el lema de la fila es la preposición
  que exige), así "ir" y "a" no están escritos en el código. Solo vale con "ir" en el
  tiempo de la fila: "fueron a ver" no es un futuro.
- **R10. Negación.** `NEG` delante del verbo da polaridad negativa, también delante del
  futuro con "ir a" ("no van a llegar").
- **R11. Posesivos.** El poseedor es el pronombre del lema del posesivo ("nuestro" →
  *nosotros*), con la persona y el número de la fila de ese pronombre. "su" y "sus"
  tienen varios poseedores posibles (`su|ustedes,él,ellos,usted`) y la frase no dice
  cuál; se usa el primero, *ustedes*, porque todas las preguntas van dirigidas a los
  alienígenas: "Queremos su planeta" → `anir ulesh vael thal` / `lom zi ʔenka thüm shavi`.
  Para hablar de un tercero hay que nombrarlo ("el planeta de ellos" queda fuera del
  alcance de la BNF) o reordenar los candidatos en los datos, sin recompilar.
- **R12. Palabras que coinciden sin tildes.** Las claves no tienen tildes, así que "el" y
  "él", "tu" y "tú" son la misma palabra. Si el token siguiente es `NUM` o `SUST`, es
  `ART` o `POS`; si no, es `PRON` ("el mensaje" / "¿Es él…?"). Si una palabra tiene
  lectura verbal y nominal, se prefiere la verbal cuando todavía no hay verbo.

### Ejemplos de análisis

| Entrada | Recorrido | Árbol |
|---|---|---|
| ¿Cuándo llegan? | SIGNO · sint-interrog(cuando) · nucleo(sv) · SIGNO | parcial(cuando, circunstancial) · S: omitido · V: llegar 3pl presente |
| cuando llegan | sint-interrog(cuando) · nucleo(sv) | igual: la palabra interrogativa basta (R8) |
| Queremos paz | nucleo(sv, sn) | declarativa · S: omitido · V: querer 1pl presente · O: paz (R4) |
| vienen ustedes | nucleo(sv, sn=PRON) | pregunta sí/no (R8: inversión con pronombre) |
| llegarán quince naves | nucleo(sv, sn) | declarativa · S: 15 nave+pl (R4, R8) |
| ¿Quién envió el mensaje? | sint-interrog(quien) · nucleo(sv, sn) | parcial(quien, sujeto) · S: interrogativo · O: mensaje (R5) |
| Ellos no van a llegar | nucleo(sn, sv(NEG, VERBO_PERIF PREP INF)) | V: llegar 3pl futuro (ir a) negativa (R9, R10) |
| Ellos visitaron nuestro mundo | nucleo(sn, sv, sn(POS, SUST)) | O: mundo de(nosotros) (R11) |
| ¿Vieron nuestras naves? | SIGNO · nucleo(sv, sn(POS, SUST)) · SIGNO | pregunta sí/no · S: omitido · V: ver 3pl pasado · O: nave+pl de(nosotros) (R4: ver es transitivo) |
| ¿Cuántas naves vieron? | SIGNO · sint-interrog(cuantos, naves) · nucleo(sv) · SIGNO | parcial(cuantos, objeto) · S: omitido · O: nave+pl (R4, R5) |

### Implementación

El analizador está en `Sources/AxiosCore/Sintaxis/` y se usa así:

```swift
let analizador = AnalizadorSintactico(lexicon: bd)
switch analizador.analizar(tokens) {           // Result<Oracion, ErrorSintactico>
case .success(let oracion): print(oracion.texto())
case .failure(let error):   print(error.texto())   // "columna 10: palabra desconocida 'xyz'"
}
```

| Archivo | Qué hay |
|---|---|
| `Clasificacion.swift` | Los terminales: `Clasificador` da a cada token sus categorías (`ClaseToken`) consultando `vocab_es` y la morfología. También `ErrorSintactico` (motivo, línea y columna) |
| `Parser.swift` | El estado: tokens, clase de cada uno y posición. `empiezaSN` y `esCantidadONombre` son los conjuntos FIRST que deciden cada alternativa |
| `Sintagmas.swift` | `sn()`, `determinante()`, `nominal()`, `sv()`, `verbo()`, con R1, R2, R9, R10, R11 y R12 |
| `Oracion.swift` | `entrada()`, `clausula()`, `sintInterrog()`, `nucleo()` y la construcción del árbol con R3 a R8 |
| `AnalizadorSintactico.swift` | La entrada pública `analizar(_:)` y la constante `cantidadMaxima` |

Cada no terminal es una función con el mismo nombre y su regla BNF en el comentario. El
análisis no retrocede: cada función mira el token actual (y en R12 el siguiente) para
decidir qué alternativa seguir. Antes de empezar se comprueba que todas las palabras
tengan alguna categoría; la primera que no, es un error con su columna. El parser
clasifica las palabras en orden y **para en la primera desconocida** (fallo rápido): las
que van detrás no se analizan, porque el error ya está decidido y clasificar una entrada
larga entera costaba minutos.

Los no terminales devuelven estructuras intermedias (`SNAnalizado`, `VerboAnalizado`…)
que conservan el token y los datos de concordancia, y al final `construir` aplica las
reglas de papeles y tipo de oración y arma la `Oracion`. Las pruebas están en
`SintagmasTests` (cada no terminal por separado), `SintaxisTests` (frases del enunciado y
reglas R1 a R12) y `SenalesSintaxisTests` (la salida del decodificador de los días 1 a 7).

Alcance: las frases con adverbios ("antes", "ya"), pronombres átonos ("los vimos") o
indefinidos ("ninguna") quedan fuera de la gramática del enunciado y se rechazan con la
columna de la palabra que no encaja (señales 1, 4 y 6).

### Enganche con el pipeline y traza

El pipeline (P1) llama a P2 después del corrector, con los tokens corregidos:

```swift
var traza = Traza()                    // la misma que recorre todas las fases
let analizador = AnalizadorSintactico(lexicon: bd)
switch analizador.analizar(tokens, traza: &traza) {   // Result<Oracion, ErrorSintactico>
case .success(let oracion): // → generadores de Kethari y Ozh (P3)
case .failure(let error):   // → motivo del registro: error.texto()
}
```

Antes de analizar, `AdaptadorTokens.adaptar` deja los tokens como los espera la BNF sin
cambiar su texto ni su posición: corta en el primer `.fin` (y lo agrega si falta), quita
la puntuación que llegue como `.palabra` (".", ","), y convierte en `.interrogacion` o
`.numero` los signos y cifras que lleguen como `.palabra`. Si el analizador léxico
entrega exactamente el contrato de `Modelos.swift`, no cambia nada.

Cada paso de P2 agrega una fase a la traza (`axios traducir "…" --traza`):

```
[morfologia]    Cuándo: — | llegan: llegar 3pl presente
[clasificacion] ¿ SIGNO · Cuándo INTERROG · llegan VERBO · ? SIGNO · FIN
[sintaxis]      entrada[¿] › clausula[Cuándo] › sintInterrog[Cuándo] › nucleo[llegan] › sv[llegan] › verbo[llegan]
[arbol]         parcial(cuando, circunstancial) · S: omitido · V: llegar 3pl presente · O: —
```

| Fase | Qué muestra |
|---|---|
| `morfologia` | Las lecturas de cada palabra: verbo con sus rasgos (todas si es ambigua, separadas por "/"), `inf` si es infinitivo, `+pl` si es un sustantivo en plural, "—" si no tiene ninguna, y "sin analizar" si va detrás de la primera palabra desconocida |
| `clasificacion` | Los terminales de la BNF de cada token; una palabra ambigua muestra todas sus categorías ("el PRON/ART"), una sin categoría "desconocida" y una que va detrás de la primera desconocida "sin analizar" |
| `sintaxis` | El recorrido: cada no terminal visitado con el token donde empezó. Es la derivación por la BNF; si hay un error, termina en el no terminal donde falló |
| `arbol` | `Oracion.texto()`, o `error · columna N: motivo` |

## Normalizador

Primera fase del pipeline (`Sources/AxiosCore/Normalizacion/Normalizador.swift`). Deja la
pregunta como la espera el analizador léxico sin conocer ninguna palabra: solo usa las
clases de caracteres de Unicode.

| Entrada | Regla | Salida |
|---|---|---|
| `QUEREMOS Paz` | minúsculas | `queremos paz` |
| `¿Cuándo vendrán?` | sin tildes; "¿" y "?" se conservan | `¿cuando vendran?` |
| `AÑO` | la ñ se conserva (es otra letra) | `año` |
| `cu´ando` | acento suelto de otro teclado: se quita sin separar | `cuando` |
| `pingüino`, `navës` | la diéresis solo se quita de la u; en otra letra se deja y la rechaza el analizador léxico con su columna | `pinguino`, `navës` |
| `¿¿llegan???` | signos de pregunta repetidos cuentan como uno | `¿llegan?` |
| `¡Queremos paz!`, `naves,llegan.` | otra puntuación separa palabras | `queremos paz`, `naves llegan` |
| `9.999 naves` | un punto con exactamente tres cifras detrás es separador de miles | `9999 naves` |
| `1,5 naves`, `3.14`, `3-4`, `-5`, `5%`, `5-` | cualquier otro signo pegado a un número se deja; lo rechaza el analizador léxico, nunca se adivina otra cantidad | `1,5 naves` |
| `llegaron 15.`, `(15) naves`, `¡15!` | la puntuación normal de la frase alrededor de un número sigue separando | `llegaron 15`, `15 naves` |
| `  cuando \t llegan ` | un solo espacio entre palabras, sin espacios en los extremos | `cuando llegan` |
| `nave$` | un símbolo que no es puntuación se deja; lo rechaza el analizador léxico | `nave$` |

El resultado es un `TextoNormalizado`: el texto y, para cada carácter, su columna en la
entrada original (`columnaOriginal(_:)`). En `"¿CUÁNDO   llegan?"` la *l* de *llegan* está
en la columna 9 del texto normalizado y en la 11 del original. Así los errores del
analizador léxico y del sintáctico señalan lo que escribió el usuario.

### Números en letras

Con un `Lexicon` (`Normalizador(lexicon: bd)`), el normalizador cambia los números
escritos en letras por cifras (`NumerosEnLetras.swift`). Las palabras están en
`data/numeros_es_v0.7.txt` (categoría `numeral` de `vocab_es`), con su valor `v` y su `tipo`:

| tipo | Ejemplos | Valor |
|---|---|---|
| `unidad` | cero, quince, veintiséis | 0 a 29 |
| `decena` | treinta, noventa | 30 a 90 |
| `centena` | cien, ciento, doscientas | 100 a 900 |
| `mil` | mil | multiplica el grupo anterior |
| `conector` | y | une decena y unidad |

Cada grupo de tres cifras es `[centena] [decena [y unidad] | unidad]`, y "mil" multiplica
el grupo que tiene delante (o 1 si va solo): "nueve mil novecientos noventa y nueve" →
9 × 1000 + 900 + 90 + 9 = 9999. Se lee el número más largo posible; una palabra que no
encaja empieza otro ("dos tres" → "2 3"). "un"/"una" llevan `solo=compuesto`: no empiezan
un número, así "una nave" queda igual y "treinta y una naves" pasa a "31 naves". Las
cifras toman la columna de la primera palabra del número. Un valor mayor que 9 999 se
convierte igual y lo rechaza la regla R1 del analizador sintáctico.

## Autómata

El analizador léxico del español (`Sources/AxiosCore/Lexico/AnalizadorLexico.swift`) es
un AFD escrito a mano con su tabla de transiciones explícita. Recibe el texto ya
normalizado y produce los tokens del contrato de `Modelos.swift` (`.palabra`,
`.numero(Int)`, `.interrogacion`, `.fin`) con la columna que tenían en la entrada original.

Clases de caracteres: **letra** (incluida la ñ), **dígito** (0-9), **signo** (¿ ?),
**espacio** y **otro**.

| Estado \ Clase | letra | dígito | signo | espacio | otro |
|---|---|---|---|---|---|
| **inicio** (aceptación) | enPalabra | enNumero | enSigno | inicio | error |
| **enPalabra** (aceptación) | enPalabra | error | enSigno | inicio | error |
| **enNumero** (aceptación) | error | enNumero | enSigno | inicio | error |
| **enSigno** (aceptación) | enPalabra | enNumero | enSigno | inicio | error |
| **error** (sumidero) | — | — | — | — | — |

```mermaid
stateDiagram-v2
    [*] --> inicio
    inicio --> enPalabra: letra
    inicio --> enNumero: dígito
    inicio --> enSigno: signo
    enPalabra --> enPalabra: letra
    enPalabra --> enSigno: signo
    enPalabra --> inicio: espacio
    enNumero --> enNumero: dígito
    enNumero --> enSigno: signo
    enNumero --> inicio: espacio
    enSigno --> enPalabra: letra
    enSigno --> enNumero: dígito
    enSigno --> enSigno: signo
    enSigno --> inicio: espacio
    enPalabra --> error: dígito / otro
    enNumero --> error: letra / otro
    inicio --> error: otro
    enSigno --> error: otro
```

- Un token termina cuando el autómata cambia de estado: `enPalabra → inicio` cierra una
  palabra y `enNumero → enSigno` cierra un número. Cada signo es un token aparte, también
  si van seguidos.
- Al terminar la entrada se cierra el último token y se agrega `.fin`, con la columna que
  sigue al final del texto original.
- Errores, con la columna original: carácter no válido (`nave$`), cifra pegada a una
  palabra (`nave1`), letra pegada a un número (`15naves`) y número demasiado grande para
  un `Int`. Un número mayor que 9 999 no es error léxico: lo rechaza el sintáctico (R1).
- `AnalizadorLexico.texto(_:)` da la línea de la traza:
  `¿ SIGNO@1 · cuando PALABRA@2 · llegan PALABRA@9 · 15 NUM@16 · ? SIGNO@18 · FIN@19`.

## Corrector

El corrector (`Sources/AxiosCore/Correccion/Corrector.swift`) recibe los tokens del
analizador léxico y cambia cada palabra mal escrita por la más cercana del vocabulario
español, con una distancia de Levenshtein propia.

```
corregir(palabra):
    si está en el vocabulario o la morfología la reconoce → no se toca
    umbral ← 0 si tiene ≤ 2 letras, 1 si tiene ≤ 6, 2 si tiene más
    candidatas ← vocabulario + formas generadas que la morfología reconoce
    elegir la candidata a menor distancia
    si la distancia > umbral o hay empate → no se corrige
```

- **Distancia de Levenshtein:** el mínimo de inserciones, borrados y sustituciones de
  letras. Se calcula con programación dinámica guardando solo dos filas de la tabla
  (`Corrector.distancia`).
- **Formas generadas:** las formas regulares ("llegan", "naves") no están en
  `vocabularioEspanol()` porque la morfología las analiza. Para cada final de la palabra
  que sea una terminación de `vocab_es` se prueban los verbos y sustantivos conocidos con
  ese final: "lelgaron" termina en "-aron", así que se prueba "llegaron" (llegar + -aron),
  y gana con distancia 2.
- **Umbral según la longitud:** dos cambios en una palabra corta ya la convierten en otra.
  Por eso "tienen" (6 letras) no se cambia por "venen" (distancia 2).
- **Palabras reales que el manual no traduce:** Levenshtein no distingue un error de una
  palabra correcta que el sistema no conoce, y "llevan" se cambiaba por "llegan". El archivo
  `data/espanol_sin_traduccion_v0.7.txt` (formato `vocab_es`) declara palabras frecuentes sin
  traducción: verbos como llevar, dar o tener y palabras como "de", "del" o "en". Las formas
  irregulares van completas (tiene, dijo…), porque una raíz irregular valdría para todas las
  personas ("tien-" daría "tienemos"). El corrector las reconoce y no las toca; un verbo llega
  al generador, que explica que no tiene traducción, y las demás dan "palabra desconocida".
- **Solo corrige hacia palabras que se pueden traducir:** las candidatas (del vocabulario o
  generadas) tienen que tener forma en Kethari u Ozh, o ser gramaticales (artículos,
  pronombres, interrogativos). Así "compran" no se cambia por "comeran" ni "tienemos" por
  "tienes": corregir hacia una palabra que no se traduce no ayuda y confunde.
- **Límite de tamaño:** las palabras de más de 30 letras no se intentan corregir. Con eso, y
  con el índice de `vocab_es`, se prueban todos los finales de la palabra sin coste. El
  vocabulario útil (y sus verbos y sustantivos traducibles) se calcula una sola vez por
  pregunta, y solo si alguna palabra hay que corregirla (`Corrector.Vocabulario`).
- **No altera palabras válidas:** antes de buscar candidatas se pregunta a
  `Morfologia.reconoce`, así "vendrán", "fue" o "enviaron" no se tocan.
- **Si no sabe, no cambia nada:** una palabra muy distinta o con dos candidatas a la
  misma distancia se deja igual, y el analizador sintáctico la rechaza como desconocida.
- Cada token corregido conserva su columna. `Corrector.texto(_:)` da la línea de la
  traza: `kuando → cuando (1) · lelgaron → llegaron (2)`.

## Morfología

La morfología (`Sources/AxiosCore/Morfologia/Morfologia.swift`) recibe una palabra y
dice qué es: de "vendrán" saca *venir, 3.ª persona plural, futuro*; de "naves", *nave en
plural*. No hay ninguna terminación ni ningún verbo escrito en el código: todo está en
`data/vocab_es_v0.7.txt` (tabla `vocab_es`) y en el léxico. El código solo trae el
algoritmo, así que un verbo regular nuevo funciona con solo agregarlo al léxico, y un
irregular se arregla con una fila de datos.

### Datos (`vocab_es`)

| Categoría | Ejemplo | Para qué sirve |
|---|---|---|
| `terminacion_presente` / `_pasado` / `_futuro` | `-aron\|ar\|terminacion_pasado\|p=3;n=pl;t=pasado;base=raiz` | Qué persona, número y tiempo marca una terminación, y a qué clase de verbo (-ar, -er, -ir) se aplica |
| `raiz_irregular` | `vendr-\|venir\|raiz_irregular\|t=futuro` | Raíz que sustituye a la regular en un tiempo |
| `raiz_excluida` | `ven-\|venir\|raiz_excluida\|t=pasado` | Raíz regular que el verbo no usa en ese tiempo |
| `verbo` | `fue\|ser,ir\|verbo\|p=3;n=sg;t=pasado` | Forma supletiva: se toma entera |
| `infinitivo` | `ir\|ir\|infinitivo\|` | Verbo sin traducción propia en el léxico |
| `transitividad` | `ver\|ver\|transitividad\|tr=transitivo` | Si el verbo pide objeto: `transitivo`, `intransitivo` o `copulativo` (regla R4). Una fila por cada verbo del léxico y por `ir` |
| `terminacion_plural` | `-ces\|z\|terminacion_plural\|n=pl` | Plural de los sustantivos (el lema es lo que se repone) |

`base=infinitivo` indica que la terminación va pegada al infinitivo entero (el futuro:
llegar-án); `base=raiz`, que va pegada a la raíz (lleg-an). `clase=er` en una raíz
irregular dice con qué clase se conjuga si no es la de su verbo (estuv-ieron).

### Algoritmo para un verbo

```
analizarVerbo(forma):
    c ← clave(forma)                                  # minúsculas, sin tildes
    si c es una forma supletiva → devolver sus lecturas (un rasgo por cada lema)
    para cada corte, de la terminación más larga a la más corta:
        raíz ← c[..corte]    terminación ← "-" + c[corte..]
        para cada fila de terminación verbal con esa forma:
            irregulares ← lemas de "raíz-" como raiz_irregular en ese tiempo
            regulares   ← si base=infinitivo: [raíz]  si no: [raíz + clase] por clase
                          menos los lemas de "raíz-" como raiz_excluida en ese tiempo
            quedarse con los que son verbos conocidos (léxico o infinitivo de vocab_es)
        si hubo alguna lectura → devolverlas todas (sin repetir)
    devolver []
```

Ejemplos:

| Forma | Corte que funciona | Lectura |
|---|---|---|
| enviaron | envi + -aron (pasado, -ar) | enviar 3pl pasado |
| vendrán | vendr + -an (futuro, raíz irregular) | venir 3pl futuro |
| vienen | vien + -en (presente, raíz irregular, venir es -ir) | venir 3pl presente |
| queremos | quer + -emos (presente, -er) | querer 1pl presente |
| venimos | ven + -imos | venir 1pl presente (el pasado se descarta: `ven-` está excluida) |
| enviamos | envi + -amos | enviar 1pl presente **y** enviar 1pl pasado |
| llego | lleg + -ó / -o | llegar 3sg pasado **y** llegar 1sg presente (sin tildes "-ó" y "-o" son iguales) |
| van | forma supletiva | ir 3pl presente |

Si una forma tiene varias lecturas se devuelven todas, en el orden del archivo de datos:
la morfología no adivina, y el analizador sintáctico elige con el contexto. Por eso la
fila de `-ó` (3.ª del pasado) va antes que la de `-o` (1.ª del presente): sin contexto,
"llego" es "llegó" (regla R6). Para los
sustantivos se hace lo mismo con `terminacion_plural`: "luces" → luc + -es → luz.

### Interfaz

- `analizarVerbo(_:) -> [AnalisisVerbal]`: lecturas como verbo conjugado (rasgos,
  procedencia regular/raíz irregular/supletiva y terminación usada).
- `infinitivo(_:) -> String?`: el infinitivo si la forma lo es ("ir a + infinitivo").
- `analizarSustantivo(_:) -> [AnalisisNominal]`: lema en singular y número.
- `etiquetar(_ tokens:) -> [AnalisisToken]`: todo lo anterior para cada token `.palabra`,
  con su posición; `Morfologia.texto(_:)` es la línea de la traza. "Van a llegar" sale
  como `van: ir 3pl presente | a: — | llegar: inf llegar`: el futuro perifrástico lo
  reconoce el analizador sintáctico, porque abarca tres palabras.
- `reconoce(_:) -> Bool`: para el corrector ortográfico. Las formas regulares ("llegan")
  no están en `vocabularioEspanol()` porque se analizan; el corrector debe preguntar aquí
  antes de corregir una palabra.

## Modelo de datos

El esquema está en `Sources/AxiosCore/Recursos/schema.sql` y se puede ejecutar varias
veces sin error (`CREATE ... IF NOT EXISTS`).

```mermaid
erDiagram
    carga ||--o{ lexico : "aporta"
    carga ||--o{ regla : "aporta"
    carga ||--o{ senal : "aporta"
    senal ||--|{ senal_palabra : "se divide en"

    carga {
        INTEGER id PK
        TEXT archivo
        TEXT tipo "lexico | reglas | senales | vocab_es"
        TEXT version_manual
        REAL cargada_en
        INTEGER filas
        TEXT errores
    }
    lexico {
        INTEGER id PK
        TEXT es
        TEXT es_clave
        TEXT lengua "kethari | ozh"
        TEXT forma
        TEXT categoria
        INTEGER carga_id FK
        REAL vigente_desde
        REAL vigente_hasta
    }
    regla {
        INTEGER id PK
        TEXT lengua "kethari | ozh"
        TEXT clave
        TEXT valor
        INTEGER carga_id FK
        REAL vigente_desde
        REAL vigente_hasta
    }
    senal {
        INTEGER id PK
        INTEGER dia
        TEXT voz
        TEXT transcripcion
        TEXT salida
        INTEGER carga_id FK
    }
    senal_palabra {
        INTEGER senal_id PK, FK
        INTEGER posicion PK
        TEXT forma
    }
    vocab_es {
        INTEGER id PK
        TEXT forma
        TEXT lema
        TEXT categoria
        TEXT rasgos
    }
    pregunta {
        INTEGER id PK
        REAL fecha
        TEXT original
        TEXT normalizada
        TEXT correcciones_json
        TEXT kethari
        TEXT ozh
        INTEGER valida_k
        INTEGER valida_o
        TEXT motivo
        TEXT traza
    }
```

**carga.** Registra cada archivo importado: nombre, tipo (`lexico`, `reglas`, `senales`
o `vocab_es`), versión del manual, momento de la carga, filas aceptadas y errores
encontrados. Sirve de auditoría: cada fila de `lexico`, `regla` y `senal` apunta a la
carga que la trajo, así se sabe de qué versión del manual viene un dato.

**lexico.** Diccionario español → Kethari/Ozh. Hay una fila por palabra española y
lengua; `es` guarda la palabra tal como aparece en el manual y `es_clave` la forma
normalizada que se usa para buscar. `forma` es la palabra en la lengua destino y
`categoria` su clase (pronombre, sustantivo, verbo, interrogativo, número). Tiene dos
índices: por español (para traducir) y por forma (para la orden `palabra` y para cruzar
con las señales).

**regla.** Parámetros gramaticales de cada lengua como pares clave/valor: orden de la
oración, sufijos y marcas de tiempo, negación, partículas, base numérica, etc. El
traductor lee estas reglas en vez de tenerlas escritas en el código, por eso cambiar la
gramática no obliga a recompilar.

**senal.** Las señales recibidas: día, voz (kethari, ozh o desconocida), transcripción y
la salida del decodificador. La restricción `UNIQUE (dia, voz, transcripcion)` evita
duplicar una señal si el mismo archivo se carga dos veces.

**senal_palabra.** La transcripción de cada señal partida en palabras con su posición.
Permite preguntar en qué señales aparece una forma y compararla con el léxico. Se borra
en cascada con su señal.

**vocab_es.** Vocabulario español con lema, categoría y rasgos (por ejemplo persona,
número y tiempo de un verbo conjugado). Lo usan el corrector ortográfico y el análisis
morfológico para reconocer palabras de la pregunta. `BaseDatos` la lee una sola vez y la
guarda en memoria indexada por la clave sin tildes (`entradasEspanol`): la morfología y el
corrector la consultan una vez por cada corte posible de cada palabra, y leer la tabla
entera en cada consulta hacía que una palabra larga tardara minutos. El índice se descarta
en cualquier escritura de `vocab_es` y al deshacer una transacción, así nunca muestra algo
distinto de lo que hay en la BD.

**pregunta.** Historial de traducciones: la pregunta original, su versión normalizada,
las correcciones ortográficas aplicadas (JSON), el resultado en cada lengua, si cada
traducción pasó la validación, el motivo si no, y la traza de las fases. El índice por
`fecha` sirve a la orden `historial desde <fecha>`.

**Apertura, concurrencia e integridad.** Cada orden de la CLI es un proceso con su propia
conexión, y dos órdenes pueden coincidir (dos terminales, o un `cargar` largo mientras se
traduce). Al abrir, `BaseDatos` hace cuatro cosas. `sqlite3_busy_timeout` de 5 s: si otra
conexión está escribiendo, se espera a que termine en vez de fallar con "database is
locked", y las transacciones empiezan con `BEGIN IMMEDIATE` para pedir la escritura al
principio. `PRAGMA journal_mode=WAL`: quien lee no bloquea a quien escribe ni al revés, así
`historial` y `palabra` funcionan durante una carga; el modo queda guardado en el archivo, y
si no se puede activar se sigue en el modo por defecto. `PRAGMA user_version`: `schema.sql`
solo se ejecuta si vale menos de 1 (el esquema actual), así abrir no pide la escritura en
cada orden; una BD anterior sin `user_version` pasa una vez por el esquema
(`CREATE ... IF NOT EXISTS`) y queda marcada. `PRAGMA quick_check`: si la BD está dañada se
dice al abrir ("La base de datos está dañada (…). Bórrela y ejecute `axios inicializar`."),
porque las lecturas tratan un error como "no hay filas" y una página rota daba respuestas
falsas. Antes de `exit()` el programa llama a `BaseDatos.cerrar()`: al cerrar la última
conexión, SQLite pasa el `-wal` al archivo principal y borra `-wal` y `-shm`, así
`axios.db` queda completa por sí sola (`exit()` no ejecuta `deinit`, y sin esa llamada todo
quedaba en el `-wal`). Si el archivo o su carpeta no se pueden escribir, la BD se abre solo
para leer: inmutable si no hay un `-wal` con datos (en modo WAL, SQLite no podría leerla de
otra forma en una carpeta de solo lectura) y en solo lectura normal si lo hay (un proceso
que no cerró), porque "inmutable" ignoraría el `-wal` y se leería una BD vieja o vacía.
Al registrar, la pregunta se guarda con 1.000 caracteres como máximo y la traza con 20.000.

### Versionado de léxico y reglas

Una corrección del manual **no borra filas**. Cuando llega un significado nuevo, la fila
vigente se cierra poniendo `vigente_hasta = ahora` y se inserta otra con
`vigente_desde = ahora` y `vigente_hasta = NULL`. Así siempre se puede responder "qué
significaba X en la fecha F":

```sql
SELECT forma FROM lexico
WHERE es_clave = :x AND lengua = :lengua
  AND vigente_desde <= :f
  AND (vigente_hasta IS NULL OR vigente_hasta > :f);
```

La traducción actual es la fila con `vigente_hasta IS NULL`. Las fechas se guardan como
`REAL` (segundos Unix con fracción, `Date.timeIntervalSince1970`) para que las
comparaciones sean exactas y no dependan del formato de texto ni de la zona horaria.

## Validadores

Los validadores comprueban si una frase en Kethari u Ozh es gramatical. Están en
`Sources/AxiosCore/Validacion/` y se usan desde la CLI con
`axios validar <kethari|ozh> "<frase>"`. Responden con un `ResultadoValidacion`: si es
válida, la estructura reconocida (por ejemplo `[S ir] [O yorr] [V mi] [PREG]`); si no, el
motivo y la columna donde está el problema.

### Tokenizador (AFD)

`TokenizadorAlien` es un autómata finito determinista escrito a mano, con la tabla de
transiciones explícita en el código (sin expresiones regulares). Separa la frase en
palabras con su columna y solo admite el guion entre dos letras (números como `a-b`).

Clases de caracteres: **letra** (cualquier letra, incluidas `ʔ` y `ü`), **guion** (`-`),
**espacio** y **otro**.

| Estado \ Clase | letra | guion | espacio | otro |
|---|---|---|---|---|
| **inicio** (aceptación) | enPalabra | error | inicio | error |
| **enPalabra** (aceptación) | enPalabra | trasGuion | inicio | error |
| **trasGuion** | enPalabra | error | error | error |
| **error** (sumidero) | — | — | — | — |

- `inicio → enPalabra` abre una palabra y guarda su columna; `enPalabra → inicio` la cierra.
- El estado `trasGuion` existe porque después de un guion solo puede venir una letra:
  así se rechazan `ra-` (guion al final), `-sel` (guion al inicio) y `a--b` (dos guiones).
- Si la entrada termina en `trasGuion` también es error. Al final se agrega un token `fin`.
- Cualquier carácter de la clase **otro** (`#`, cifras, signos) es error con su columna.

### BNF de Kethari

```
<oracion>  ::= [<interrog>] <sn>* <verbo> [<preg>]
<sn>       ::= <pronombre> | [<numero>] [<pronombre>] <nombre>
<nombre>   ::= raiz-sustantivo [sufijo_plural]
<verbo>    ::= [prefijo_negacion] raiz-verbo [sufijo_pasado | sufijo_futuro]
<numero>   ::= <cifra> { separador_numero <cifra> }
<preg>     ::= particula_pregunta
```

Restricciones que se comprueban además de la gramática:

- Sujeto obligatorio: antes del verbo hay al menos un `<sn>` o un `<interrog>`.
- Si hay `<interrog>`, la `<preg>` final es obligatoria.
- Un número mayor que 1 delante de un nombre exige `sufijo_plural` en el nombre.
- Cada cifra debe existir en Kethari y el valor debe ser menor que base^6.
- El verbo va al final; solo puede seguirle la `<preg>`.
- Un pronombre seguido de un nombre es poseedor + nombre cuando ya hay sujeto; si es el
  primer sintagma, el pronombre es el sujeto (`ir yorr mi ka` → `[S ir] [O yorr]`), salvo
  que así sobre un sintagma: entonces es el poseedor del sujeto (`ulesh kumesh ombra thal`
  → `[S ulesh kumesh] [O ombra]`, "sus naves quieren un mensaje").
- Antes del verbo caben como mucho el sujeto y un objeto (solo el objeto si el
  interrogativo es el sujeto).

Análisis de afijos: primero se busca la palabra completa en el léxico (así los pronombres
plurales, que el manual define como palabras propias, no se confunden con raíz + plural);
si no está, se quitan el prefijo y los sufijos que dicen las reglas y se busca la raíz con
la categoría que corresponde (plural solo en sustantivos, tiempo y negación solo en verbos).

### BNF de Ozh

```
<oracion>   ::= [<tiempo>] [negacion] <verbo> <particula> <resto>
<resto>     ::= <sn> {<sn>} [<interrog>] | <interrog-sujeto>
<tiempo>    ::= marca_pasado | marca_futuro
<verbo>     ::= [prefijo_pregunta] raiz-verbo
<particula> ::= una de la regla "particulas"
<sn>        ::= <pronombre> | [<numero>] <nombre> [<pronombre>]
<numero>    ::= <cifra> { separador_numero <cifra> }
```

Restricciones:

- Una sola marca de tiempo y solo al inicio.
- La partícula va justo después del verbo.
- Sujeto obligatorio: al menos un `<sn>` después de la partícula, salvo que lo que siga sea
  un interrogativo de la regla `interrogativo_sujeto` (`wis`): ese interrogativo es el sujeto
  (`ʔoka ʔasur mar wis` → `[T ʔoka] [V ʔasur] [P mar] [S wis]`).
- El `<interrog>` solo puede ir al final y solo si el verbo lleva `prefijo_pregunta`.
- Los nombres no llevan plural: una forma con sufijo no existe en el léxico de Ozh y se
  rechaza como palabra desconocida.
- El poseedor va detrás del nombre (`thüm ʔenka`).

### Implementación

Cada no terminal es una función del analizador descendente recursivo (`oracion`, `sn`,
`nombre`, `verbo`, `numero`, `preg` en Kethari; `oracion`, `tiempo`, `verbo`, `particula`,
`sn`, `nombre`, `numero` en Ozh). Antes de analizar se comprueba que todas las palabras se
puedan clasificar; la primera que no, se informa como `palabra desconocida` con su columna.

Ninguna palabra, afijo ni partícula está escrita en el código: las categorías salen del
léxico (`Lexicon.categoria`), los afijos, marcas, partículas, base y separador de las
reglas (`Lexicon.regla`), y el valor de cada cifra de la traducción de "0", "1", "2"...
Si el manual cambia una regla, basta con cargarla.

### Independencia del generador (rúbrica #13)

Los validadores no importan ni llaman a ninguna función de generación (traducción). Solo
dependen del protocolo `Lexicon` y del tokenizador. Así comprueban lo que produce el
generador de forma independiente: si el generador tuviera un error, el validador no lo
heredaría, y una frase mal generada se rechaza. Un test usa un `LexiconFalso` con palabras
inventadas para demostrar que la gramática no depende de ningún vocabulario concreto.

## Árbol intermedio

El analizador sintáctico no produce texto en otra lengua: produce un árbol (`Oracion`, en
`Sources/AxiosCore/Arbol/ArbolIntermedio.swift`) que describe la pregunta en términos del
español y que leen los dos generadores. Así hay un solo análisis del español y dos
generadores que no se conocen entre sí; agregar una lengua nueva sería escribir solo su
generador.

```mermaid
classDiagram
    Oracion --> TipoOracion
    Oracion --> Sujeto
    Oracion --> NodoVerbo
    Oracion --> SN : objeto?
    TipoOracion --> Interrogativo : preguntaParcial
    Sujeto --> SN : explicito
    SN --> Nucleo
    SN --> Pronombre : poseedor?
    Nucleo --> Pronombre : pronombre
    NodoVerbo --> RasgosVerbo
```

- **Oracion**: tipo (declarativa, pregunta de sí/no o pregunta parcial con su
  interrogativo), sujeto, verbo y objeto opcional.
- **Sujeto**: explícito (un SN), omitido (persona y número salen del verbo) o el propio
  interrogativo ("¿Quién…?").
- **SN**: núcleo (pronombre o sustantivo con su número), cantidad ya convertida a número y
  poseedor opcional. Los artículos no se guardan.
- **NodoVerbo**: `RasgosVerbo` (infinitivo, persona, número, tiempo), polaridad y la marca
  `perifrastico` para el futuro con "ir a".
- **Interrogativo**: su lema y qué pregunta (sujeto, objeto o circunstancia).

La pregunta parcial lleva el interrogativo como valor asociado del tipo, así no se puede
construir una pregunta parcial sin interrogativo ni una declarativa con uno. El contrato
completo, con reglas y ejemplos para los generadores, está en `docs/contrato-arbol.md`.

## Generadores de Kethari y Ozh

Están en `Sources/AxiosCore/Traduccion/`. Reciben la `Oracion` del árbol intermedio y no
vuelven a mirar el español. Toda palabra sale de `Lexicon.traduccion` y todo orden, afijo,
partícula y posición de `Lexicon.regla`: en el código no hay ninguna palabra de Kethari ni
de Ozh.

| Pieza | Qué hace |
|-------|----------|
| `ConversorNumeros` | Escribe un número dividiendo entre la `base` de la lengua (6 en Kethari, 10 en Ozh) y uniendo las cifras con `separador_numero`: 15 → `ra-sel` / `ois-ulo`. Límite: valor < base^6, el mismo que el validador |
| `BaseGenerador` | Lo común: buscar palabras y reglas, reponer el sujeto omitido desde `vocab_es`, colocar S, O y V según `orden`, y armar el sintagma `[número] [poseedor] nombre` según `posicion_numero` y `posicion_poseedor` |
| `GeneradorKethari` | SOV; `nu-` + raíz + `-ok`/`-ime`; plural `-esh` (obligatorio si el número es mayor que 1); interrogativo al inicio y `ka` al final; "nosotros" siempre `anir` |
| `GeneradorOzh` | `[ʔoka/venu] [ne]` + VSO con partícula detrás del verbo (`zi` en afirmaciones, `mar` en preguntas); `ʔa-` en el verbo de toda pregunta e interrogativo al final; sin plural; poseedor detrás |

Cada generador tiene dos entradas: `generar` (estricta: una palabra sin traducción es un
error) y `traducir` (la que usa el traductor: devuelve una `Traduccion` con el texto y las
palabras sin respaldo explicadas). Las decisiones (base 6, anir, partícula, ʔoka, corchetes)
están en la bitácora con fecha y test.

## Pipeline y traza

`Pipeline.traducir` (`Sources/AxiosCore/Pipeline/Pipeline.swift`) une todas las fases. Tiene
la firma de `CLI.Traductor`, así la CLI lo recibe sin cambiar su código.

```
pregunta
  → Normalizador (P1)          minúsculas, tildes, signos, números en letras
  → AnalizadorLexico (P1)      AFD: tokens con su columna original
  → Corrector (P1)             Levenshtein contra el vocabulario
  → AnalizadorSintactico (P2)  morfología, BNF y árbol intermedio
  → GeneradorKethari / GeneradorOzh (P3)
  → validarKethari / validarOzh (P4)
  → Retrotraductor (P1)        lo aprobado, de vuelta al español
  → RegistroPregunta           la CLI lo guarda siempre en la BD
```

Cómo cumple las tres condiciones de Axios:

| Condición | Qué hace el pipeline |
|---|---|
| 1. Ninguna pregunta se pierde | Siempre devuelve un `RegistroPregunta`. Si una fase falla, el motivo dice cuál y en qué columna ("error léxico: columna 14: carácter no válido '$'"). Una pregunta de más de 40 palabras (contadas después del analizador léxico, no por espacios) o con una palabra de más de 30 letras se responde enseguida con ese motivo, en el mismo formato que el límite de caracteres de la CLI ("pregunta demasiado larga (41 palabras; máximo 40)"), y deja la fase `[limite]` en la traza |
| 2. No sale lo que no se puede volver a leer | Cada traducción pasa por su validador; si la rechaza, esa lengua queda sin traducción (no se imprime ni se guarda) y el motivo dice por qué y qué se intentó; el intento queda en la traza |
| 3. No se inventa nada | Si el generador retuvo alguna palabra sin respaldo, esa lengua queda sin traducción y el motivo explica la palabra. La otra lengua sale igual |

Con `axios traducir "<pregunta>" --traza` se ve cada fase:

```
[entrada]         ¿Cuándo llegarán nuestras cinco naves?
[normalizacion]   ¿cuando llegaran nuestras 5 naves?
[lexico]          ¿ SIGNO@1 · cuando PALABRA@2 · llegaran PALABRA@9 · nuestras PALABRA@18 · 5 NUM@27 · …
[correccion]      sin cambios
[morfologia]      … (P2)
[clasificacion]   … (P2)
[sintaxis]        … (P2)
[arbol]           parcial(cuando, circunstancial) · S: 5 nave+pl de(nosotros) · V: llegar 3pl futuro · O: —
[kethari]         kom pai anir kumesh vinime ka
[ozh]             venu ʔasur mar ulo gor ʔenka wem
[validacion]      kethari: válida [INT kom] [S pai anir kumesh] [V vinime] [PREG] | ozh: válida …
[retrotraduccion] K: ¿cuándo · 5 nave de nosotros · llegar/venir [futuro]? | O: …
```

## Retrotraducción

`Retrotraductor` (`Sources/AxiosCore/Retrotraduccion/Retrotraductor.swift`) devuelve al
español una frase en Kethari u Ozh. Sirve para comprobar qué se va a transmitir y qué se
creía en una fecha que significaba cada palabra.

1. Valida la frase con `validarKethari` / `validarOzh`. Si no es válida, no se
   retrotraduce: se devuelve el motivo y la columna.
2. Lee la estructura que da el validador (`[INT kom] [S ulesh] [V vinime] [PREG]`).
3. Busca cada palabra con `significados(forma:lengua:en:)`, en la fecha pedida o con lo
   vigente. Los afijos (plural, negación, tiempo, pregunta) y las marcas de tiempo salen de
   las reglas; los números se leen en la base de cada lengua.
4. Arma una glosa en orden español: interrogativo · sujeto · verbo · objeto.

| Lengua | Frase | Retrotraducción |
|---|---|---|
| Kethari | kom ulesh vinime ka | ¿cuándo · ustedes · llegar/venir [futuro]? |
| Kethari | ra-sel kumesh vinok | 15 nave · llegar/venir [pasado] |
| Kethari | anir ulesh nukorok | nosotros · no ver [pasado] · ustedes |
| Ozh | ʔasur mar shavi wem | ¿cuándo · ustedes · llegar/venir [mar]? |
| Ozh | ʔoka kesh zi oruvi thüm ʔenka | ellas/ellos · visitar [pasado] · mundo/planeta de nosotros/nosotros incluyente [zi] |

Es una glosa y no español conjugado: con varios significados se muestran todos
("llegar/venir") y la partícula de Ozh queda entre corchetes, como en el decodificador,
porque su significado no está en los datos. Con fecha, "iresh tekaesh nuthal" da
"tierra" antes de la corrección de la semana 2 y "territorio reclamado" después.

## Análisis de errores

### Traducción (P3)

Los generadores distinguen tres clases de problema y nunca inventan una forma:

| Clase | Ejemplo | Qué pasa |
|-------|---------|----------|
| Palabra sin respaldo: no está en el léxico | "ir" como verbo principal: está en `vocab_es` (para "ir a") pero no en `lexico` | Se retiene: `[ir]`, "ir: no está en el léxico, no se puede traducir a Kethari" |
| Palabra sin respaldo: sin forma en la lengua | "tierra" en Kethari tras la corrección de la semana 2 (teka pasó a "territorio reclamado") | Se retiene: `iresh [tierra] nuthal`; en Ozh sigue siendo `mak` y la frase sale completa |
| Número no representable | 50 000 en Kethari (necesita 7 cifras en base 6) | Se retiene en cifras: `[50000] kumesh vinok`, con el motivo |
| Dato roto | Falta la regla `orden` o `marca_pasado`, o `particula_afirmacion` no está en `particulas` | Es un error (`ErrorGeneracion.faltaRegla`): no se genera la frase, porque el problema no es de la pregunta sino de los datos |

La palabra retenida queda en español, entre corchetes y sin afijos (`[correr]`, no
`nu[correr]ok`), para que se vea qué parte no es de la lengua destino. El validador no
acepta los corchetes, así que una traducción incompleta nunca se registra como válida.

**Diferencias conocidas con las señales.** Las frases generadas son válidas en su lengua,
pero no siempre iguales a la transcripción, por decisiones documentadas:

- Kethari, señales 2 y 7: sale `anir` donde la señal trae `anul`, porque el español no dice
  si el oyente está incluido y se decidió no adivinarlo.
- Ozh, partícula: con `zi` para afirmar y `mar` para preguntar coinciden las señales 1, 4, 5
  y 8; la 2, 3, 9 y 10 traen `tho` y la 6 y 7 traen `mar` en afirmaciones.
- Ozh, señal 4: "No vimos ninguna nave" no trae `ʔoka`; el generador lo pone porque lo
  dice `marca_pasado`.

### Casos no traducibles

- **"¿Quién llegó?" en Ozh** (resuelto el 2026-12-02). Antes salía `ʔoka ʔasur mar wis` y el
  validador la rechazaba porque exigía un sintagma después de la partícula. Ahora `wis`, que
  la regla `interrogativo_sujeto` ya declaraba sujeto, cuenta como tal, igual que `sem` en
  Kethari: sale `sem vinok ka` y `ʔoka ʔasur mar wis` (ver la bitácora).
- **"¿Cuántos ciclos esperarán ustedes?" en Kethari** se traduce, pero el interrogativo
  queda separado de su nombre (`kai ulesh lunesh tepime ka`), porque la regla
  `posicion_interrogativo = inicio` lo manda al principio de la frase.
- **"territorio reclamado" (corrección de la semana 2).** La corrección da a `teka` un
  significado de dos palabras. En el español no hay un sustantivo compuesto "territorio
  reclamado" (ni "territorio" en `vocab_es`), así que "Ellos no quieren territorios
  reclamados" (señal 8) se detiene en el analizador sintáctico con
  `palabra desconocida 'territorio'` y su columna. El sistema retiene la frase y explica el
  motivo en vez de inventar una forma; la pregunta queda registrada sin traducción. Lo prueba
  el par `ellos no quieren territorios reclamados|—|—|territorio` de `Tests/pares.txt`.
- **Frases que no llegan a los generadores.** Las que el analizador sintáctico rechaza
  ("Antes enviamos…", "no los vimos a ustedes", "ninguna nave", la voz desconocida de la
  señal 6, "Ya los escuchamos") se informan con su columna en esa fase (bitácora
  2026-11-21) y no se intentan traducir.

### Pruebas que lo respaldan

Los ocho pares de P3 en `Tests/pares.txt` (ver [Pruebas](#pruebas)) llevan frases en
español por todo el pipeline con los datos reales: números en base 6 y 10 (6, 15, 26, 36 y
12) y posesivos delante y detrás, también en una pregunta. Los casos de error están en `DesconocidasTests`, `GeneradorKethariTests`,
`GeneradorOzhTests` y `NumerosTests`.

### Base de datos y cargador (P4)

Ataques de la auditoría de robustez de la base de datos (bitácora del 2026-12-03, "Blindaje
de la base de datos"). Cada fila tiene su test, que falla si se desactiva el arreglo.

| Ataque | Antes | Ahora |
|--------|-------|-------|
| Cargar una palabra de miles de letras en el léxico y traducir con una errata | El corrector tardaba 24 s con 8.000 letras y días con 1 MB | Error de línea "palabra de más de 30 letras" (`Corrector.maximoLetras`); la pregunta tarda lo normal |
| Cargar `nave\|kumo\|gor\|sustantivo` con el manual ya cargado | Dos formas vigentes; la traducción cambiaba sin aviso | Error de línea "'nave' ya es 'kum' en kethari; para cambiarla use CORRECCION"; nada cambia |
| Regla `base` 0, 1, -5, 999 o "abc" | Se cargaba; luego el número no se traducía | Error de línea con el rango del validador (2 a 10) |
| `cargar` de una carpeta o de un archivo sin permiso de lectura | "no se encontró el archivo" | "es una carpeta, no un archivo" / "sin permiso de lectura" |
| Señal con voz inventada (`pepito`, `es`) | Se guardaba | Error de línea: kethari, ozh o desconocida |
| `vocab_es` con la misma forma y categoría vacía dos veces | Dos filas | Una fila (comparación con `IS`) |
| Línea con un carácter nulo | Se guardaba cortada en el NUL | Error de línea "carácter nulo en la línea" |
| Un millón de líneas rotas | 74 MB de salida y 69 MB en `carga.errores` | Los primeros 50 errores y "…y N más"; `errores: N` es el total |
| Cambiar lema o rasgos en `vocab_es` y volver a cargar | "omitidas": el cambio no llegaba a una BD ya creada | Se actualiza y cuenta como `actualizadas`; un cambio de categoría al recargar el mismo archivo da un aviso |
| `traducir`, `historial` o `palabra` durante un `cargar` grande | "database is locked" al abrir | `historial` y `palabra` leen sin esperar (WAL). `traducir` espera hasta 5 s para registrar; si la carga dura más (300.000 señales: 26 s), no muestra nada y da "no se pudo registrar … No se transmite nada.", código 1 |
| 40 `traducir` a la vez | 1 de 40 registradas (dos a la vez: ~70 % perdidas) | 40 de 40 (`busy_timeout`) |
| `chmod 444 axios.db` y traducir | Mostraba la traducción y luego "no se pudo registrar" | Solo "Error: no se pudo registrar la pregunta (…). No se transmite nada.", código 1 |
| Dañar una página de la BD sin tocar la cabecera | "palabra desconocida" o una corrección inventada, registrada como buena | No se abre: "La base de datos está dañada (…). Bórrela y ejecute `axios inicializar`." |
| BD en una carpeta `chmod 555` (también con un `-wal` pendiente de un `kill -9`) | Se leía (modo por defecto) | Se sigue leyendo aunque esté en WAL; escribir da error |
| `traducir` con 100.000 caracteres | Rechazada, pero guardada entera dos veces | Rechazada; se guardan 1.000 caracteres y la traza recortada |
| `inicializar` fuera de la raíz del repo | Seis errores "no se encontró el archivo" | Un mensaje: `No encuentro la carpeta data/ en <ruta>. Ejecute desde la raíz del repo.` |

Lo que ya resistía y se volvió a comprobar: inyección SQL en `traducir`, `palabra`,
`historial`, `validar` y `retro` (todo va con `sqlite3_bind_*`), `Ctrl+C` o `kill -9` a mitad
de un `cargar` (la carga es una transacción: al reabrir no queda nada a medias), `AXIOS_DB`
apuntando a una carpeta inexistente o a un archivo que no es una BD (mensaje claro, código 1)
y fechas imposibles en `historial desde`.

## Pruebas

### Pares pregunta → traducción (rúbrica #23)

Los pares están en `Tests/pares.txt` (UTF-8, LF, separador `|`), no en el código, para que
cualquiera agregue uno sin tocar Swift:

```
# autor|español|kethari esperado|ozh esperado[|trozo del motivo]
P4|ellos enviaron veintiséis mensajes|iresh mok-ra ombraesh salok|ʔoka dra zi oruvi dav-sab vesh
P4|no queremos tierra|—|ne lom zi ʔenka mak
P4|ellos enviaron diez mil naves|—|—|10000
```

- `—` en una lengua: esa lengua **no** debe traducirse (palabra sin forma vigente, sin
  respaldo o rechazada por el validador).
- Si no se traduce a ninguna, un 5.º campo da un trozo del motivo que debe aparecer en el
  registro ("telescopio", "10000", "pregunta vacía").
- Las líneas que empiezan con `#` y las vacías se ignoran. El resultado esperado se calcula a
  mano desde el manual (`data/` y esta memoria), no copiando lo que imprime el sistema.

`ParesTests` lee el archivo desde la raíz del repositorio (`raizRepo()`), abre una BD
`:memory:`, ejecuta `inicializar` y carga `senales_semana2.txt`, y pasa cada pregunta por la
CLI con `Pipeline.traducir`, igual que `axios traducir` (así la pregunta vacía también se
prueba). Una lengua cuenta como traducida solo si hay texto y su validador lo aprobó.

| Test | Qué comprueba |
|------|---------------|
| `testCadaParDaLaTraduccionEsperada` | Cada par da lo esperado en Kethari, en Ozh y en el motivo, y se registra una sola vez. No se detiene en el primer fallo: cada diferencia se informa con línea del archivo, autor, pregunta, esperado y obtenido |
| `testLosEsperadosSonValidosYHayAlMenosTreinta` | Toda traducción esperada que no es `—` pasa `validarKethari` / `validarOzh`, así un par mal escrito se detecta solo. Además exige al menos 30 pares; con 39 se ejecuta completo |
| `testCadaAutorTieneAlMenosOchoPares` | Cada integrante (P1 a P4) tiene al menos 8 pares; si a alguno le faltan, el mensaje dice cuántos. Hoy todos llegan, así que se ejecuta completo |

Pares por autor:

| Autor | Pares | Enfoque |
|-------|-------|---------|
| P1 | 8 | Números en letras (hasta 9 999), sin tildes, mayúsculas y correcciones ortográficas ("lelgarán", "estrelas", "quremos") |
| P2 | 10 | Tiempos (también "ir a + infinitivo"), negación, posesivos, sujeto omitido e interrogativos (qué, cuándo, dónde, cuántos, quién), el sujeto omitido con verbo transitivo ("¿vieron nuestras naves?") y "¿Cuándo llegó?", que sin tilde ni sujeto es 3.ª del pasado |
| P3 | 12 | Números en base 6 y 10 y posesivos (8), y trampas que no deben traducirse ("Sí.", "Se" y "Sen": no son formas de ser), y "¿Quién llegó?", con el interrogativo como único sujeto en las dos lenguas |
| P4 | 9 | Datos: semana 2 ("tierra" sin forma vigente en Kethari y la señal 9), números en letras en base 6 (26 y 100), lo que no se transmite (palabra desconocida, más de 9 999, pregunta vacía y el concepto de dos palabras "territorio reclamado") y posesivo plural en una pregunta |
| Total | 39 (mínimo 30) | |

## CLI e historial (P4)

La CLI (`Sources/AxiosCore/CLI/CLI.swift`) no imprime: `CLI.ejecutar(_:)` devuelve el texto
y `Sources/axios/main.swift` lo muestra. Así cada orden se prueba en `CLITests` sin capturar
la salida estándar.

### Órdenes

| Orden | Qué hace |
|-------|----------|
| `traducir "<pregunta>" [--traza]` | Pasa la pregunta por `Pipeline.traducir`, muestra Kethari y Ozh (válida, rechazada o sin traducción) y el motivo, y la registra. Con `--traza`, antes muestra la salida de cada fase |
| `cargar <archivo>` | Carga un archivo de léxico, reglas, vocabulario o señales y correcciones. El tipo se detecta por el contenido; informa nuevas, omitidas y errores con su línea |
| `inicializar` | Carga en orden `lexico_v0.7`, `reglas_v0.7`, `vocab_es_v0.7`, `numeros_es_v0.7`, `espanol_sin_traduccion_v0.7` y `senales_semana1` desde `./data` (la semana 2 va aparte, con `cargar`) |
| `historial [desde AAAA-MM-DD]` | Lista las preguntas registradas, con fecha, resultado y motivo |
| `palabra <término>` | Lo vigente en las tres lenguas, todas las versiones con sus fechas y archivo, y las señales donde aparece (también con plural o negación) |
| `validar <kethari\|ozh> "<frase>"` | El validador de esa lengua: estructura si es válida, motivo y columna si no |
| `retro <kethari\|ozh> "<frase>" [--fecha AAAA-MM-DD]` | La retrotraducción de P1 (`Retrotraductor`). Si la frase no valida, muestra el motivo del validador. Con `--fecha`, cada palabra se lee con el significado vigente al final de ese día |

**Línea `Corregido:`.** Si el corrector cambió alguna palabra, `traducir` lo muestra siempre,
también sin `--traza`, antes de los resultados: `Corregido: nabes → naves` (varias, separadas
por coma). Quien pregunta tiene que saber qué se tradujo en realidad.

### Registro único de cada pregunta

La regla "ninguna pregunta se pierde" se cumple en un solo sitio: `CLI.traducir` llama a
`bd.registrar` exactamente una vez por pregunta, después de obtener el registro. El pipeline
no escribe en la BD: siempre devuelve un `RegistroPregunta` (con traducciones o con el
motivo) y no lanza errores. Así:

- no hay doble registro, porque solo hay un llamado a `registrar`;
- se registran también la pregunta vacía (motivo "pregunta vacía", sin llegar al pipeline),
  la de más de 500 caracteres sin contar los espacios de los extremos (`CLI.longitudMaxima`;
  motivo "pregunta demasiado larga (N caracteres; máximo 500)", tampoco llega al pipeline
  y deja la fase `[limite]` en la traza, como los límites del pipeline;
  la frase más larga del alcance ronda los 120) y las que fallan en cualquier fase;
- el pipeline se puede probar sin BD de escritura y la CLI con un traductor falso.

Lo prueban `CLITests.testConElPipelineCadaPreguntaSeRegistraUnaVez` (cuenta las filas
después de cada pregunta, incluidas las que fallan) y `testTraducirVacioSeRegistra`.

### Historial, fechas y zona horaria

`pregunta.fecha` se guarda como instante (segundos desde 1970, sin zona). La CLI recibe la
zona horaria en su `init` (`TimeZone.current` en el programa, UTC fija en los tests) y la usa
para leer `desde AAAA-MM-DD` (el inicio de ese día en esa zona) y para mostrar las fechas.
Una fecha mal escrita ("ayer", "2026-13-45", "26-1-1", "2026-1-5") se rechaza con un mensaje,
no se adivina: tiene que ser exactamente `AAAA-MM-DD` y un día que exista. Lo mismo vale
para `retro --fecha`.

**Código de salida.** El programa termina con 0 si la orden se hizo (también cuando una
frase es inválida o una pregunta no se pudo traducir: eso es una respuesta) y con 1 si la
orden falló: orden desconocida, uso incorrecto, fecha mal escrita, archivo que no se pudo
cargar o error al registrar. Así un script sabe si algo salió mal.

### Base de datos: `AXIOS_DB`

El programa abre `axios.db` en el directorio actual, o la ruta de la variable de entorno
`AXIOS_DB` si está definida (el CI la pone en el directorio temporal del runner). Si no se
puede abrir, lo dice por la salida de errores y termina con código 1. Para empezar de cero
basta con borrar el archivo y volver a `inicializar`.

### "Qué se envió, cuándo y qué significaba cada palabra entonces"

Se responde cruzando dos fechas que la BD ya guarda:

1. **Qué se envió y cuándo:** `historial` da `pregunta.fecha` y las frases en Kethari y Ozh
   de cada pregunta.
2. **Qué significaba cada palabra entonces:** en `lexico`, una corrección no borra filas:
   cierra la vigente (`vigente_hasta`) e inserta la nueva (`vigente_desde`). La fila válida en
   la fecha *f* es la que cumple `vigente_desde <= f` y (`vigente_hasta` nulo o `> f`).
   `palabra` muestra esos intervalos y `retro --fecha` los aplica a una frase entera.

Ejemplo real (BD limpia: `inicializar`, dos preguntas, `cargar` de la semana 2 y una tercera
pregunta):

```
$ axios historial
#1  2026-12-02 16:35  ¿Cuándo llegan?  →  K: kom iresh vin ka | O: ʔasur mar oruvi wem
#2  2026-12-02 16:35  ¿Cuántas nabes enviaron?  →  K: kai iresh kumesh salok ka | O: ʔoka ʔadra mar oruvi gor wak
#3  2026-12-02 16:35  no queremos tierra  →  K: — | O: ne lom zi ʔenka mak  [Kethari sin traducción: tierra: está en el léxico pero no tiene forma vigente en Kethari]

$ axios palabra teka
Palabra: teka

Vigente:
  español: territorio reclamado  ·  kethari: teka  ·  ozh: —

Versiones:
  kethari: teka = tierra  [2026-12-02 → 2026-12-02]  (lexico_v0.7.txt)
  kethari: teka = territorio reclamado  [2026-12-02 → vigente]  (senales_semana2.txt)

Señales:
  día 8 kethari: iresh tekaesh nuthal
```

Con el manual cargado una semana antes que la corrección, la misma frase se lee distinto
según la fecha:

```
$ axios retro kethari "iresh tekaesh nuthal" --fecha 2026-11-20
español: ellas/ellos · no querer · tierra [plural]
estructura: [S iresh] [O tekaesh] [V nuthal]
significados al 2026-11-20

$ axios retro kethari "iresh tekaesh nuthal"
español: ellas/ellos · no querer · territorio reclamado [plural]
estructura: [S iresh] [O tekaesh] [V nuthal]
```

Lo prueban `CLITests.testRetroSegunLaFecha`, `testHistorialFiltrosYFechaInvalida`,
`testCargarSemana2YPalabraTeka` y `RetrotraductorTests.testSignificadoSegunLaFecha`.

## Declaración de uso de IA

El traductor **no usa inteligencia artificial en ejecución**: no hace llamadas de red ni usa
modelos de lenguaje; cada traducción sale del manual (`data/`), de las reglas y del código
escrito por el equipo. Durante el desarrollo el equipo sí usó herramientas de IA, como
permite la sección 7 del enunciado. Cada integrante declara abajo cómo las usó.

### P1 — Sofia Bermudez Gonzalez

Durante el desarrollo de lo que me correspondió (normalizador, números en letras, analizador léxico, corrector, pipeline con traza, retrotraducción, pares y README), usé Claude Code como apoyo en la parte de programación, para revisar, corregir y resolver dudas respecto al codigo. 

### P2 — Sofía Rudas

Para mi parte (morfología verbal, gramática BNF, analizador sintáctico y árbol intermedio) usé Claude, con su modelo Opus, como apoyo para revisar el código y buscar posibles errores, y para proponer soluciones cuando aparecían esos errores.

### P3 — Juan José Trujillo

Para mi parte usé Claude Code como asistente de programación. Me ayudó únicamente con los tests y a resolver algunas preguntas que tenía, pero las decisiones, la arquitectura y todo lo clave del desarrollo lo hice yo, comprobando cada resultado con los tests y los validadores, en los cuales Claude Code me ayudo. El programa no usa IA ni red mientras se ejecuta.

### P4 — Juan Sebastián Arias Rueda

Declaración de uso de inteligencia artificial

Durante el desarrollo del ejercicio se utilizaron herramientas de inteligencia artificial, específicamente Claude, de Anthropic, como recursos de apoyo para resolver dudas puntuales, realizar consultas técnicas y recibir asesoramiento relacionado con el código.

Toda la lógica del programa, la arquitectura y el desarrollo del backend fueron diseñados e implementados manualmente por mí. Los modelos de Anthropic también sirvieron de apoyo en la escritura de las pruebas (tests) y en la adaptación multiplataforma del programa, con el objetivo de garantizar su funcionamiento en Swift tanto en Linux y Windows como en macOS.

El uso de inteligencia artificial fue complementario al proceso de desarrollo, sin sustituir mi razonamiento, la toma de decisiones ni la implementación de la lógica principal del ejercicio.
