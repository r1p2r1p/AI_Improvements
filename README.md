# AI Improvements

**Mejoras de IA de combate para Pokémon Essentials v21.1.**

![Essentials](https://img.shields.io/badge/Essentials-v21.1-red)
![Licencia](https://img.shields.io/badge/licencia-MIT-blue)
![Estado](https://img.shields.io/badge/estado-activo-brightgreen)

`AI Improvements` es una capa de mejoras para la inteligencia artificial de los entrenadores en combate. Actúa como **red de seguridad**: evita que la IA malgaste turnos en movimientos inútiles, mejora sus decisiones al atacar, cambiar de Pokémon, usar objetos y mega-evolucionar, y corrige **dos cuelgues reales** del core. No reescribe la IA de Essentials — se integra de forma quirúrgica sobre sus APIs, dejando el core intacto.

> **Nota de diseño:** el plugin es una red de seguridad especialmente para entrenadores que tienen el flag `ScoreMoves` pero **no** `PredictMoveFailure`. Para entrenadores con `PredictMoveFailure`, el core ya cubre muchos de estos casos, así que el plugin no interfiere con su flujo. Además, varios handlers de scoring, cambios, objetos y mega-evolución aportan valor en todos los niveles.

---

## Índice

- [Resumen de mejoras](#resumen-de-mejoras)
- [Instalación](#instalación)
- [Sobre el nivel del entrenador](#sobre-el-nivel-del-entrenador)
- [¿En qué se diferencia del Advanced AI System?](#en-qué-se-diferencia-del-advanced-ai-system)
- [Contribuciones](#contribuciones)
- [Créditos](#créditos)
- [Licencia](#licencia)

---

## Resumen de mejoras

Los nombres de movimientos y habilidades se dan en inglés para facilitar la referencia.

### 1. Movimientos inútiles que la IA ya no repite
- **No inflige un estado a un rival que ya tiene uno.** Deja de lanzar `Toxic` a un objetivo ya paralizado (un Pokémon solo puede tener un estado primario a la vez). Contempla el caso especial de `Psycho Shift`.
- **No repite trampas de entrada ya al máximo:** `Spikes` (×3), `Toxic Spikes` (×2), `Stealth Rock` o `Sticky Web` ya colocadas.
- **No vuelve a usar `Leech Seed`** sobre un rival ya sembrado.
- **No repite efectos de equipo/campo ya activos:** `Tailwind`, `Reflect`, `Light Screen`, `Aurora Veil`, `Safeguard`, `Mist`, `Substitute`.
- **No repite efectos de un solo uso sobre el rival:** `Disable`, `Encore`, `Taunt`, `Torment`, `Heal Block`, `Embargo` y `Curse` (variante Fantasma) cuando ya están aplicados.
- **No ataca con un tipo que el rival absorbe por su habilidad:** `Water Absorb`, `Lightning Rod`, `Flash Fire`, `Storm Drain`, `Bulletproof`, `Soundproof`, `Overcoat`, etc. (respeta `Mold Breaker`).
- **No usa `Fake Out` fuera del primer turno** en el campo.

### 2. Mejores decisiones al atacar
- **No envenena/quema a un rival a punto de caer:** prefiere rematar cuando el objetivo tiene muy poca vida.
- **Rendimientos decrecientes en boosts:** deja de usar `Swords Dance` y similares cuando ya está muy potenciada.
- **Setup contextual:** valora más prepararse cuando está sana, es más rápida o el rival está débil.
- **Reacciona al Choice-lock:** si un objeto de elección la deja atascada en un movimiento que casi no daña, opta por cambiar.
- **Clima según el banquillo:** valora más montar un clima si tiene en reserva Pokémon cuyas habilidades lo aprovechan.
- **No regala estados a rivales que van a pivotar** (`U-turn`, `Volt Switch`).
- **Sube el valor de las trampas** contra rivales que cambian mucho.
- **Usa `Destiny Bond` como sacrificio inteligente** cuando va a caer (mejor aún si actúa primero).
- **Cuidado con `Sucker Punch`:** penaliza su uso cuando el rival tiene muchos movimientos de estado o puede protegerse.
- **Evita el contacto contra habilidades de represalia:** `Rough Skin`, `Iron Barbs`, `Flame Body`, `Static`, `Poison Point`, `Gooey`, `Tangling Hair`, `Cute Charm`, `Effect Spore` (respeta `Mold Breaker`, `Long Reach`, `Protective Pads`, `Punching Glove`).
- **No da estados a quien mejora con ellos:** `Guts`, `Marvel Scale`, `Quick Feet`.
- **No envenena a `Poison Heal`.**
- **No baja estadísticas a `Competitive` ni `Defiant`.**
- **No le quita el objeto a `Unburden`** (`Knock Off`, `Incinerate`, `Switcheroo`).
- **Juega con cuidado contra habilidades "bola de nieve":** `Moxie`, `Beast Boost`, `Grim Neigh`, `As One` (prioriza el KO, evita dejarlas vivas y peligrosas).

### 3. Mejores decisiones al cambiar
- **Respeta cuándo un entrenador debe cambiar y evita el "ping-pong"** infinito entre dos muros defensivos (corrige el [Issue #229](https://github.com/Maruno17/pokemon-essentials/issues/229) de Essentials).
- **Solo cambia si el relevo es netamente mejor** que el Pokémon activo (comparación justa, neutralizando sus propias trampas); si el activo está condenado igualmente, cambia sin dudar.

### 4. Mejor uso de objetos
- **No malgasta pociones** (`Full Restore`, `Max Potion`) en un Pokémon que va a ser noqueado ese mismo turno de todas formas; prefiere atacar.

### 5. Mega-evolución más inteligente
- **Guarda la mega para cuando hace falta:** si ya es más rápida y va a noquear igual sin mega-evolucionar, la reserva (singles).
- **Aprovecha megas que cambian de tipo o crean clima:** valora los ataques según lo que dará la mega — p. ej. Mega Feraligatr (ataques `Normal` que pasan a `Dragon`) o Mega Meganium (sol permanente que potencia `Fire` y `Solar Beam`/`Solar Blade`).

### 6. Correcciones de bugs graves
- **Cuelgue con `Spikes`/`Toxic Spikes` al máximo:** el core indexaba fuera de rango (`nil * n` → `NoMethodError`) al valorar poner trampas ya al tope. Corregido.
- **Cierre del combate con `Encore` en turno 1 / `Struggle`:** un `Pokémon` rápido intentando `Encore` sobre un objetivo que aún no había actuado (o que usó `Struggle`) **abortaba el combate entero**. Corregido.

*Para el detalle técnico (nombres internos, condiciones exactas, gating por nivel y valores de ajuste), consulta [`AI_Improvements/ESTADO_PLUGIN.md`](AI_Improvements/ESTADO_PLUGIN.md). Para la versión en lenguaje sencillo, [`AI_Improvements/GUIA_MEJORAS.md`](AI_Improvements/GUIA_MEJORAS.md).*

---

## Instalación

1. **Descarga** este repositorio (botón *Code → Download ZIP*, o clónalo con Git).
2. **Copia la carpeta `AI_Improvements/`** dentro de la carpeta `Plugins/` de tu proyecto de Pokémon Essentials v21.1. La estructura debe quedar así:
   ```
   TuProyecto/
     Plugins/
       AI_Improvements/
         001_ai_improvements.rb
         meta.txt
         GUIA_MEJORAS.md
         ESTADO_PLUGIN.md
   ```
3. **Arranca el juego.** Essentials compila los plugins al iniciar; no hay nada más que configurar.

> **Requisito:** Pokémon Essentials **v21.1**. El plugin usa las APIs de puntuación de IA (`GeneralMoveScore`, `GeneralMoveAgainstTargetScore`) y los métodos de switch/item/mega de esa versión.

---

## Sobre el nivel del entrenador

Cada entrenador tiene un "nivel de IA" (*skill*). Muchas mejoras funcionan con **cualquier** entrenador; otras solo se activan en niveles medio o alto:

| Nivel de IA | Qué se activa |
|---|---|
| Salvaje (skill 0–15) | Prácticamente nada: los Pokémon salvajes no tienen `ScoreMoves`. |
| Entrenador básico (16–31) | Handlers sin gate (movimientos inútiles, contacto, estados a habilidades…). |
| Medio (`medium_skill?`, ≥32) | + decisiones dependientes de PS, clima con banquillo, anti-pivote, `Destiny Bond`, anti ping-pong. |
| Alto (`high_skill?`, ≥48) | + umbral de mejora al cambiar, no malgastar pociones, reservar la mega, reacción al Choice-lock. |

---

## ¿En qué se diferencia del Advanced AI System?

> **Atribución honesta.** Cinco de los handlers de scoring de este plugin (los relacionados con `Destiny Bond`, `Sucker Punch`, castigo por contacto, habilidades que mejoran con estado y `Poison Heal`) y dos mecanismos de cambio (anti ping-pong y umbral de mejora del relevo) toman **referencias de diseño** —lógica y números, **no código literal**— del plugin de terceros **Advanced AI System**, adaptándolas a las APIs reales del core de Essentials. Un candidato adicional (una regla proactiva de `Destiny Bond` contra el rival) se **descartó** tras probarlo, porque el core ya lo cubre y su penalización estaba invertida. El resto del plugin (redundancias de estado/efectos, boosts, clima, megas específicas, fixes de crashes y todo el gating por nivel) es implementación propia.

La siguiente tabla resume el **enfoque** de `AI Improvements` y su relación con el Advanced AI System. No pretende ser una auditoría exhaustiva del otro plugin:

| Aspecto | AI Improvements | Advanced AI System |
|---|---|---|
| **Enfoque** | Capa quirúrgica y acotada: corrige casos concretos y añade scoring puntual | Sistema de IA más amplio, usado aquí como referencia de diseño |
| **Relación con el core** | Se integra sobre las APIs reales (`GeneralMoveScore`, alias de switch/item/mega); el core queda **intacto** | Fuente original de varias ideas de scoring |
| **Origen de la lógica** | Implementación propia; 5 handlers adaptan lógica/números (no código) del AAS | Diseño de referencia de esos 5 handlers |
| **Gating por nivel** | Respeta las *skill bands* del motor (`medium_skill?`, `high_skill?`, `HPAware`, `ConsiderSwitching`) | — |
| **Fixes de cuelgues** | Incluye 2 correcciones de crashes del core (`Spikes` al máx., `Encore` turno 1 / `Struggle`) | — |
| **Megas específicas** | Handlers para Mega Feraligatr y Mega Meganium (tipo/clima previos a la transformación) | — |
| **Idioma / documentación** | Español, con guía accesible + documento técnico | — |

Puedes usar `AI Improvements` de forma independiente. No se ha auditado su compatibilidad simultánea con el Advanced AI System; si usas ambos, comprueba que no pisen los mismos handlers.

---

## Contribuciones

¿Encontraste un bug o tienes una sugerencia? Abre un **[Issue](https://github.com/r1p2r1p/AI_Improvements/issues)** en GitHub. Al reportar un problema, incluye por favor:

- La versión de Pokémon Essentials.
- El nivel de IA del entrenador implicado (si lo sabes).
- Los Pokémon, movimientos y habilidades en juego cuando ocurrió.
- Pasos para reproducirlo y qué esperabas que hiciera la IA.

Las *pull requests* son bienvenidas para correcciones y nuevas ideas de scoring.

---

## Créditos

- **vlxj97** — autor del plugin.
- **La Base de Sky** ([SkyFangames](https://github.com/SkyFangames)) — proyecto de fangame donde nació el plugin.
- **Pokémon Essentials** — [Maruno17](https://github.com/Maruno17/pokemon-essentials) y colaboradores.
- **Advanced AI System** — referencia de diseño para 5 handlers de scoring (ver arriba).

Pokémon es propiedad de Nintendo / Game Freak / The Pokémon Company. Este es un proyecto de fans sin ánimo de lucro.

---

## Licencia

Distribuido bajo licencia **MIT**. Consulta el archivo [`LICENSE`](LICENSE) para el texto completo.
