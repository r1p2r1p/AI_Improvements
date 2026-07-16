# Changelog

Todos los cambios notables de este proyecto se documentan en este archivo.

El formato se basa en [Keep a Changelog](https://keepachangelog.com/es-ES/1.1.0/)
y el proyecto sigue [Versionado Semántico](https://semver.org/lang/es/).

Los nombres de movimientos y habilidades se dan en inglés.

## [1.0.0] - 2026

Primera versión pública. Compatible con Pokémon Essentials **v21.1**.

### Añadido

#### Movimientos inútiles evitados (efectos/estados redundantes)
- Evita infligir un estado a un objetivo que ya tiene un estado primario (contempla `Psycho Shift`).
- Evita repetir trampas de entrada ya al máximo: `Spikes` (×3), `Toxic Spikes` (×2), `Stealth Rock`, `Sticky Web`.
- Evita repetir `Leech Seed` sobre un rival ya sembrado.
- Evita repetir efectos de equipo/campo ya activos: `Tailwind`, `Reflect`, `Light Screen`, `Aurora Veil`, `Safeguard`, `Mist`, `Substitute`.
- Evita repetir efectos de un solo uso ya aplicados al rival: `Disable`, `Encore`, `Taunt`, `Torment`, `Heal Block`, `Embargo`, `Curse` (variante Fantasma).
- Evita atacar con un tipo que el rival absorbe/anula por habilidad: `Water Absorb`, `Lightning Rod`, `Flash Fire`, `Storm Drain`, `Bulletproof`, `Soundproof`, `Overcoat`, etc. (respeta `Mold Breaker`).
- Evita usar `Fake Out` fuera del primer turno en el campo.
- Penaliza apilar un segundo estado de daño residual cuando el rival ya sufre `Leech Seed` + veneno/quemadura.

#### Mejores decisiones al atacar (scoring de movimientos)
- Penaliza envenenar/quemar a un objetivo con muy poca vida (prefiere rematar).
- Aplica rendimientos decrecientes a los boosts de estadísticas ya altas (`Swords Dance` y similares).
- Premia el setup cuando el contexto es favorable (usuario sano, más rápido o rival débil).
- Reacciona al Choice-lock: hunde la puntuación de un movimiento bloqueado que casi no daña, para disparar el cambio (efectivo en `high_skill?`).
- Valora el clima según los abusadores en el banquillo (habilidades que aprovechan sol/lluvia/etc.).
- Penaliza estados de larga duración contra rivales que pueden pivotar (`U-turn`, `Volt Switch`).
- Sube el valor de las trampas de entrada contra rivales que pivotan.
- Usa `Destiny Bond` de forma proactiva como jugada de sacrificio (escalado por PS y orden de turno).
- Penaliza `Sucker Punch` según la probabilidad de fallo (proporción de movimientos de estado del rival y presencia de `Protect`).
- Penaliza movimientos de contacto contra habilidades de represalia: `Rough Skin`, `Iron Barbs`, `Flame Body`, `Static`, `Poison Point`, `Gooey`, `Tangling Hair`, `Cute Charm`, `Effect Spore` (respeta `Mold Breaker`, `Long Reach`, `Protective Pads`, `Punching Glove`).
- Penaliza infligir estado a habilidades que mejoran con él: `Guts`, `Marvel Scale`, `Quick Feet`.
- Penaliza envenenar a `Poison Heal`.
- Penaliza movimientos que bajan estadísticas contra `Competitive` y `Defiant`.
- Penaliza quitar el objeto (`Knock Off`, `Incinerate`, `Switcheroo`) a `Unburden`.
- Ajusta el scoring contra habilidades "bola de nieve" (`Moxie`, `Beast Boost`, `Grim Neigh`, `As One`): prioriza el KO y evita dejarlas vivas y peligrosas.

#### Mejores decisiones al cambiar
- Respeta el flag `ConsiderSwitching` en los cambios forzados y evita el "ping-pong" infinito entre dos muros defensivos (corrige el Issue #229 de Essentials).
- Solo acepta un relevo si supera al Pokémon activo por un margen mínimo, comparándolo de forma justa (neutralizando las trampas propias); si el activo está condenado, cambia sin dudar.

#### Mejor uso de objetos
- No malgasta pociones de PS (`Full Restore`, `Max Potion`) en un Pokémon que va a ser noqueado ese mismo turno de todas formas; prefiere atacar.

#### Mega-evolución más inteligente
- Reserva la mega-evolución cuando el usuario en forma base ya es más rápido y tiene un golpe letal (singles).
- Valora los ataques según el tipo/clima que dará la mega antes de transformarse: Mega Feraligatr (`Normal` → `Dragon`) y Mega Meganium (sol permanente que potencia `Fire` y `Solar Beam`/`Solar Blade`).

#### Correcciones de bugs graves
- Corrige un cuelgue (`NoMethodError`) al valorar `Spikes`/`Toxic Spikes` con las capas ya al máximo.
- Corrige un cierre del combate al usar `Encore` en el primer turno (objetivo sin movimiento previo) o contra `Struggle`.

[1.0.0]: https://github.com/r1p2r1p/AI_Improvements/releases/tag/v1.0.0
