# Estado del plugin AI_Improvements

Documento de referencia del plugin `Plugins/AI_Improvements/001_ai_improvements.rb` (1708 líneas) en su estado actual. Pensado para leerse sin haber seguido el desarrollo paso a paso.

> **Propósito del plugin (cabecera del archivo):** es una *red de seguridad* para entrenadores que tienen el flag `ScoreMoves` pero **no** `PredictMoveFailure`. Para entrenadores **con** `PredictMoveFailure`, el core ya devuelve `MOVE_FAIL_SCORE` en su `MoveFailureCheck` / `MoveFailureAgainstTargetCheck` antes de que corran los handlers de puntuación, así que en esos casos el plugin no interfiere. La mayoría de los handlers son, por tanto, correcciones que sólo se notan en el subconjunto `ScoreMoves`-sin-`PredictMoveFailure`, más varios handlers de scoring y de switch/item/mega que sí aportan a todos los niveles.

---

## Sección 1 — Inventario de handlers y fixes

Nomenclatura de la columna **Registro**: `GMS` = `Battle::AI::Handlers::GeneralMoveScore.add(...)` (puntúa el movimiento en sí), `GMATS` = `Battle::AI::Handlers::GeneralMoveAgainstTargetScore.add(...)` (puntúa el movimiento contra un objetivo concreto), `alias` = monkey-patch con `alias_method` sobre `class Battle::AI`.

### 1. Status y efectos redundantes
Handlers que evitan repetir un efecto que ya está activo.

| Handler / Fix · símbolo | Registro | Para qué sirve | Skill flag | Bug del core que corrige |
|---|---|---|---|---|
| **A** · `:no_infligir_status_a_objetivo_ya_statuseado` | GMATS (L47) | Marca inútil un movimiento de estado puro si el objetivo ya tiene un estado primario (no se apilan); caso especial Psycho Shift. | ninguno | El scorer de estado del core cae a `MOVE_BASE_SCORE` en vez de `MOVE_USELESS_SCORE` cuando `pbCanXXX?` falla, sin PredictMoveFailure. |
| **B** · `:no_hazard_ya_al_maximo` | GMS (L95) | Marca inútiles las trampas de entrada ya al máximo (Púas ≥3, Púas Tóxicas ≥2, Trampa Rocas presente, Red Viscosa presente). | ninguno | Sin PredictMoveFailure el rival reusa trampas ya al tope. |
| **D** · `:status_redundante_con_residual` | GMATS (L202) | −8 por envenenar/quemar a un objetivo que ya tiene Drenadoras **y** un estado residual a la vez; sin penalización con solo Drenadoras. | ninguno | Valor marginal de apilar una segunda fuente de daño residual. |
| **M** (Fix #9) · `:leech_seed_redundante` | GMATS (L703) | Marca Drenadoras inútil si el objetivo ya está sembrado. | ninguno | El `MoveFailureAgainstTargetCheck` de Drenadoras solo corre con PredictMoveFailure; espeja a Handler A para Drenadoras. |
| **W** · `:efecto_equipo_campo_ya_activo` | GMS (L1556) | Marca inútil un movimiento de efecto de bando/campo ya activo: Viento Afín, Reflejo, Pantalla Luz, Velo Aurora (exige nieve/granizo), Velo Sagrado, Neblina y Sustituto. | ninguno | Sin PredictMoveFailure el scorer de efecto sigue premiando un efecto ya activo → re-lanza y pierde el turno. (Espacio Raro excluido: es un toggle.) |
| **X** (Fix #9-bis) · `:efecto_volatil_target_ya_activo` | GMATS (L1604) | Marca inútil un volátil de objetivo ya activo: Deshabilitación, Otra Vez, Mofa, Tormento, Anticura, Embargo y Maldición (solo rama Fantasma). | ninguno | El `MoveFailureAgainstTargetCheck` de estos solo corre con PredictMoveFailure. (Bostezo excluido: su scorer ya se protege.) |
| **Y** (Fix #12a) · `:target_absorbs_move_by_ability` | GMATS (L1661) | Marca inútil un movimiento de daño si el objetivo absorbe/es inmune a su tipo por habilidad (Absorbe Agua, Pararrayos, Absorbe Fuego, Cacho Poder, Antibalas, Insonorizar, Superguarda…), vía el helper del core `ai.pokemon_can_absorb_move?`; respeta Rompemoldes. | ninguno | Sin PredictMoveFailure el core nunca corre `pbImmunityByAbility` y `rough_damage` solo mira efectividad de tipo → la IA lanza p.ej. Agua contra Absorbe Agua prediciendo daño. (Levitación excluida: se resuelve por efectividad.) |
| **U** (Fix #12b) · `:fake_out_solo_primer_turno` | GMATS (L1282) | Marca Falso Tortazo (`FlinchTargetFailsIfNotUserFirstTurn`) inútil si `user.turnCount > 0` (no es el primer turno en el campo). | ninguno | El core lo tiene como `MoveFailureCheck` que solo corre con PredictMoveFailure; si no, Falso Tortazo hereda el +8 de FlinchTarget y se spamea. |

> **Nota de etiquetado:** en el código el Handler Y aparece rotulado como “Fix #12”; se documenta aquí como **#12a** para distinguirlo de **#12b** (Falso Tortazo, Handler U).

### 2. Scoring de movimientos
Handlers que ajustan la puntuación de un movimiento según el contexto.

| Handler · símbolo | Registro | Para qué sirve | Skill flag | Bug del core que corrige |
|---|---|---|---|---|
| **C** · `:status_inutil_target_bajo_hp` | GMATS (L174) | Penaliza envenenar/quemar a un objetivo con poca vida: inútil por debajo del 15% de PS, −15 por debajo del 25%; se salta si el usuario no tiene ataque. | **HPAware** | El core solo escala Envenenar por PS (y no escala Quemar); añade umbrales duros y extiende a quemadura. |
| **E** · `:boost_con_diminishing_returns` | GMS (L278) | Penaliza subirse una stat propia ya alta, consciente de la cuantía (+2/+3 usa la tabla completa desde stage 2; +1 solo suma extra en stages 4-5 para no duplicar el −10 fijo del core). | ninguno | El core no aplica rendimientos decrecientes a +2/+3 y se queda corto en stages altos. |
| **F** · `:boost_contextual_favorable` | GMS (L312) | Premia hacer setup cuando conviene (PS del usuario >70%, más rápido, o rival <50% PS), solo con stats aún bajas (stage ≤1) y con tope +15. | **HPAware** | El core no incentiva hacer setup en situaciones buenas. |
| **G** · `:choice_lock_movimiento_inefectivo` | GMS (L383) | Con Choice/Tácticas Simias bloqueado en un movimiento que hace <10% de los PS del objetivo, hunde la puntuación a `MOVE_USELESS_SCORE` para disparar el switch forzado del core. | ninguno en el handler; **efecto práctico requiere `high_skill?`** (ver nota) | Bug de Essentials donde un Pokémon con Choice repite un movimiento inútil para siempre sin replantearse cambiar. |
| **H** · `:clima_con_abusador_en_reservas` | GMS (L471) | +4 por cada Pokémon vivo en el banquillo cuya habilidad abusa del clima que se va a montar (tope +10); protege contra Compensación/Aclimatación, clima redundante/primario y Paraguas. | **medium_skill?** | El core solo mira al Pokémon activo para valorar el clima, nunca a las reservas. |
| **I** · `:status_vs_pivote_rival` | GMATS (L556) | −7 a un estado de larga duración cuando el rival activo conoce un movimiento pivote (U-turn/Voltiocambio…) y se llevaría el estado al cambiar. | **medium_skill?** | El core no anticipa que el rival se auto-cambie para sacudirse el estado. |
| **J** · `:hazards_vs_pivote_rival` | GMS (L590) | +6 a las trampas de entrada cuando un rival activo puede pivotar (cambiar seguido hace las trampas más valiosas); se aplica una sola vez. | **medium_skill?** | El core no sube el valor de las trampas contra rivales que pivotan. |
| **O** (Cand. 2) · `:destiny_bond_proactivo` | GMS (L813) | Sube Mismo Destino cuando va a morir, escalado por PS y orden de turno (más rápido +20, más lento −10; +60 a ≤25% PS, +30 a ≤40%, −40 si está muy sano, +15 vs rival boosteado); se salta si la IA ya tiene golpe letal. | **medium_skill? + HPAware** | El core nunca usa Mismo Destino proactivamente como jugada de sacrificio. |
| **P** (Cand. 3) · `:sucker_punch_riesgo` | GMATS (L878) | Penaliza Golpe Bajo según probabilidad de fallo: −40 si ≥50% del set rival es de estado, −20 si ≥25%, −15 extra si el rival conoce un Protección. | **medium_skill?** | El handler del core solo mira si el rival tiene algún ataque, no el ratio de estado ni Protección. |
| **Q** (Cand. 4) · `:contact_punishment` | GMATS (L969) | Penaliza movimientos de contacto contra habilidades de represalia (Piel Tosca/Punta Acero escalado a los PS actuales del usuario, Cuerpo Llama, Elec. Estática, Punto Tóxico, Baba/Pelo Rizado, Gran Encanto, Efecto Espora); respeta Rompemoldes, Alargamiento, Almohadillas y Guante Púgil. | ninguno (solo usa los PS propios, que la IA siempre conoce) | El core no pondera las habilidades de castigo por contacto al elegir movimiento. |
| **R** (Cand. 5) · `:guts_marvel_scale_quickfeet_penalty` | GMATS (L1002) | Penaliza infligir estado a un rival cuya habilidad mejora con estado: Agallas −60, Escama Especial −40, Pies Rápidos −30 (solo movimientos de estado). | ninguno | El core no evita alimentar estas habilidades. |
| **T** (Cand. 6) · `:poison_heal_penalty` | GMATS (L1037) | −60 por envenenar a un rival con Antídoto (el veneno lo cura en vez de dañarlo); con guard `statusMove?` para no hundir ataques con veneno secundario. | ninguno | El core no reconoce Antídoto como contraproducente para el veneno. |
| **N** (Defiant/Competitive) · `:reverse_ability_defiant_competitive` | GMATS (L1078) | Penaliza movimientos de estado que bajan stats vs Competitividad (−45) o Tenacidad (−45); protegido por `statusMove?` + `LowerTarget*` para no hundir ataques fuertes. | ninguno | El core solo maneja Trastorno, no el +2 gratis de Defiant/Competitive. |
| **S** (Unburden) · `:unburden_no_activar_rival` | GMATS (L1109) | −55 por usar un movimiento que quita/destruye/intercambia objeto (Desarme/Incinerar/Trapicheo) sobre un rival con Ligereza, que le duplicaría la Velocidad; solo si el objetivo tiene objeto activo. | ninguno | El core considera Ligereza solo para el usuario, no que se dispare la del objetivo. |
| **V** · `:snowball_ability_priority` | GMATS (L1325) | Contra rivales con Fuerza Bruta/Cambio Bestia/Crin (& As One): +15 si el movimiento noquea, −12 si lo deja en zona de peligro (<35% PS con golpe >20% pero sin KO), +12 si ya tiene +1 Atk/SpAtk. | **HPAware** | El core no modela las habilidades “bola de nieve”; las trata como a cualquier rival. |

> **Nota Handler G:** el handler en sí **no tiene gate de skill en su código** — corre para cualquier entrenador con `ScoreMoves`. Pero su efecto útil (hundir el score para que el motor decida cambiar de Pokémon) **depende de `high_skill?`**, porque el *fallback de switch forzado* que aprovecha vive en el core (`pbChooseToSwitchOut` con `terrible_moves`), no en el handler. Sin `high_skill?`, el score baja pero el core no llega a forzar el cambio.

### 3. Decisiones de switch
Fixes que mejoran cuándo y cómo cambia de Pokémon.

| Fix · método | Registro | Para qué sirve | Skill flag | Bug del core que corrige |
|---|---|---|---|---|
| **Fix #11 + Mec.1** · `pbChooseToSwitchOut` | alias (L1148-1149) | En la rama de switch forzado (`terrible_moves`): (a) `return false` salvo que el entrenador tenga `ConsiderSwitching`, y (b) `return false` si el Pokémon lleva <2 turnos en el campo y no está debilitado (anti ping-pong). | gate `ConsiderSwitching` | Issue #229 de Essentials: el guard de `ConsiderSwitching` vive en el `else`, así que los switches por `terrible_moves` ignoran el flag; además el ping-pong infinito entre dos muros (p.ej. Blissey ↔ Toxapex). |
| **Mec.2** · `choose_best_replacement_pokemon` (+ helper `aii_rate_active_sin_hazards`) | alias (L1200-1202) | Tras elegir el core un relevo, solo acepta el cambio si el candidato supera al activo por ≥ `SWITCH_MEJORA_MINIMA` (15), puntuando al activo con sus propias trampas neutralizadas; guard “activo condenado” (Canto Mortal a 1, o daño de fin de turno ≥ PS) que salta el umbral. | **high_skill?** (se salta en `terrible_moves` / relevo por debilitado) | `rate_replacement_pokemon` puntúa candidatos en absoluto y nunca compara con el activo, así que cualquier reserva por encima de 100 dispara el cambio aunque sea marginal → bucle entre Pokémon similares. |

### 4. Decisiones de item
Fixes que mejoran el uso de objetos.

| Fix · método | Registro | Para qué sirve | Skill flag | Bug del core que corrige |
|---|---|---|---|---|
| **Fix #13 / #13b** · `choose_item_to_use` (+ helpers `aii_rival_ko_garantizado_post_curacion?`, `aii_curar_inutil_siendo_mas_rapido?`, `aii_rival_noquea_desde_hp_maximo?`) | alias (L1394-1396) | Tras seleccionar el core una poción de PS para el activo, devuelve `nil` (atacar) cuando el KO es inevitable aun curando a tope — **#13** (rival más rápido + KO garantizado) y **#13b** (somos más rápidos pero curar no nos salva igual). | **high_skill?** | `choose_item_to_use` cura solo por umbral de PS sin comprobar supervivencia → malgasta Restau. Todo / Máx. Poción en un Pokémon que muere ese turno igual. |

### 5. Mega-evolución
Handlers y fixes relacionados con mega-evolucionar.

| Handler / Fix · símbolo | Registro | Para qué sirve | Skill flag | Bug del core que corrige |
|---|---|---|---|---|
| **K** · `:mega_dragonize_bonus` | GMATS (L655) | Con la mega de Mega Feraligatr registrada este turno, suma bonus (base 12, escalado por efectividad Dragón vs objetivo) a los movimientos Normal que pasarán a Dragón; se salta si Dragón es inmune. | ninguno | El scoring corre con el Pokémon aún en forma base, así que la IA no ve el tipo/stats/habilidad que dará la mega (rescata sobre todo Normal-vs-Fantasma que pasa a neutral como Dragón). |
| **L** · `:mega_megasol_bonus` | GMS (L679) | Con la mega de Mega Meganium (MEGASOL = sol permanente) registrada, +10 a movimientos Fuego y +12 a Rayo/Cuchilla Solar (sin turno de carga bajo sol). | ninguno | Misma ceguera pre-transformación: el cálculo de daño no ve el sol que creará MEGASOL. |
| **Fix #8b** · `pbEnemyShouldMegaEvolve?` | alias (L1510-1512) | Veta mega-evolucionar (devuelve false) cuando en forma base el usuario ya es más rápido que el rival **y** tiene un golpe que lo noquea — reservando la única mega para más tarde. Solo en singles. | **high_skill?** | El core mega-evoluciona “siempre que puede”, quemando la única mega del combate aunque no cambie nada ese turno. |

### 6. Wrappers anti-crash (guards migrados del core al plugin)
Dos guards anti-crash que **antes** vivían en archivos del core y **ahora viven en el plugin**, al final de `001_ai_improvements.rb` (sección "Wrappers anti-crash"). El core quedó **intacto** (revertido a su estado original). Corrigen crashes reales en el escenario exacto que el plugin soporta (`ScoreMoves` sin `PredictMoveFailure`).

**Técnica — "capturar y delegar":** `HandlerHash#add` hace `@hash[id] = handler` (sobrescribe) y `#trigger` ejecuta un único handler. Como los plugins cargan **después** del core, el plugin captura el proc del core (`Battle::AI::Handlers::MoveEffectScore["FunctionCode"]`) y re-registra el mismo function_code con un wrapper que aplica el guard y delega al original. Así el wrapper reemplaza al del core sin apilarse ni replicar la aritmética interna. (Mismo espíritu que el patrón save/restore de scoring del core.)

| Bug · handler | Qué corrige |
|---|---|
| **Crash Púas / Púas Tóxicas al máximo** · `MoveEffectScore` de `AddSpikesToFoeSide` y `AddToxicSpikesToFoeSide` | El core indexa `[10,7,5][capas]` (Púas) / `[8,5][capas]` (Púas Tóxicas); con las capas al máximo (3 / 2) el índice queda fuera de rango, devuelve `nil` y `nil * n` provoca `NoMethodError`. **Wrapper:** `next MOVE_USELESS_SCORE` cuando las capas ya están al tope, si no delega al proc original del core. |
| **Crash Otra Vez (Encore) en turno 1 / Forcejeo** · `MoveEffectAgainstTargetScore` de `DisableTargetUsingDifferentMove` | El core hace `GameData::Move.get(target…lastRegularMoveUsed)` dentro de `if user.faster_than?(target)`; sin `PredictMoveFailure` el `MoveFailureAgainstTargetCheck` que lo protege no corre, así que con `lastRegularMoveUsed` a `nil` (turno 1) o un ID no registrado (Forcejeo/`:STRUGGLE`) **aborta el combate**. **Wrapper:** `next score if !target.battler.lastRegularMoveUsed || !GameData::Move.exists?(...)`, si no delega al proc original. |

> **Nota de paridad (Encore):** el guard del core estaba tras el check de Mental Herb; el wrapper lo aplica antes de delegar. Única divergencia posible: objetivo con `lastRegularMoveUsed` nil **y** Mental Herb → el core devolvía `MOVE_USELESS_SCORE`, el wrapper devuelve `score`. Caso rarísimo y sin consecuencia (ambos desincentivan Encore).
>
> Aparte, sigue **anotado sin investigar** el "BUG POTENCIAL #4" de `HALLAZGOS_BUGS.md`: un `Unknown ID STRUGGLE` que salta durante la *ejecución* de Forcejeo (code path distinto al de Encore, no cubierto por estos wrappers). Ver Sección 3 de huecos.

### Letras reutilizadas
- La **ex-N** original (Mismo Destino contra el rival) fue **descartada** por signo de velocidad invertido; la letra **N** se reasignó a Competitividad/Tenacidad.
- La **mitad Facade de la ex-S** fue **descartada** por doble conteo; la letra **S** se reasignó a Ligereza.
- Entre M y O no hay más handlers retenidos que esas letras reasignadas.

---

## Sección 2 — Qué activa cada rango de skill

El motor (`Data/Scripts/021_AI/009_AITrainer.rb`, `set_up_skill_flags`) asigna flags según el skill del entrenador. Predicados: **`medium_skill?` = skill ≥ 32**, **`high_skill?` = skill ≥ 48**, **`best_skill?` = skill ≥ 100**.

| Skill | Flags que activa el motor |
|---|---|
| 0 (wild) | ninguno automático (los wild no tienen `ScoreMoves`) → `UsePokemonInOrder` |
| ≥1 (cualquier entrenador) | `PredictMoveFailure`, `ScoreMoves`, `PreferMultiTargetMoves` |
| ≥32 (`medium_skill?`) | + `ConsiderSwitching`, `HPAware` |
| <32 (bajo) | + `UsePokemonInOrder` |
| ≥100 (`best_skill?`) | + `ReserveLastPokemon` |

### Skill 0–15 (wild básicos)
El motor **no da `ScoreMoves`** a los Pokémon salvajes, y los handlers del plugin viven en `GeneralMoveScore`/`GeneralMoveAgainstTargetScore`, que solo corren dentro del flujo de puntuación de `ScoreMoves`. **Consecuencia: el plugin no hace prácticamente nada para wild.** (Excepción del motor: legendarios/míticos/UB salvajes suben a skill 32 si `SMARTER_WILD_LEGENDARY_POKEMON`, y entonces caen en la banda medium.)

### Skill 16–31 (entrenadores débiles, `ScoreMoves` activo)
Tienen `ScoreMoves` + `PredictMoveFailure`, pero **no** HPAware ni ConsiderSwitching ni medium/high skill.
- **Activos (handlers sin gate):** A, B, D, K, L, M, Q, R, T, N, S, U, W, X, Y (y E, scoring sin gate).
- **Inactivos:** C, F, V (piden HPAware); H, I, J, P (piden medium_skill?); O (medium+HPAware); Mec.2, Fix#13/#13b, Fix#8b (high_skill?); Fix#11/Mec.1 (necesita ConsiderSwitching); el efecto útil de G (necesita high_skill?).
- **Matiz importante:** como estos entrenadores **sí** llevan `PredictMoveFailure`, buena parte de los handlers redundantes (A, B, M, U, X, Y…) es en la práctica redundante con el core — recuerda que el plugin es red de seguridad para el caso `ScoreMoves`-sin-`PredictMoveFailure`. Lo que sí aporta a este rango son los handlers de scoring puros sin gate (E, K, L, Q, R, T, N, S, W).

### Skill 32–47 (`medium_skill?`, +HPAware, +ConsiderSwitching)
Todo lo del rango anterior **más**:
- **HPAware desbloquea:** C, F, V.
- **medium_skill? desbloquea:** H, I, J, P, y **O** (que además exige HPAware, también presente aquí).
- **ConsiderSwitching desbloquea:** empieza a poder actuar **Fix#11/Mec.1** (guard de switch forzado + anti ping-pong).
- **Aún inactivos:** Mec.2, Fix#13/#13b, Fix#8b, y el efecto útil de **G** (todos requieren high_skill?).

### Skill 48–99 (`high_skill?`)
Todo lo anterior **más** los fixes de alto nivel:
- **Mec.2** (umbral de mejora al elegir relevo).
- **Fix#13/#13b** (no malgastar pociones ante un KO inevitable).
- **Fix#8b** (reservar la mega).
- **G** pasa a funcionar de verdad: su fallback de switch forzado ante un movimiento inútil por Choice-lock requiere high_skill?.

### Skill 100 (`best_skill?`, todos los flags)
Todo lo anterior **más** el flag del motor `ReserveLastPokemon` (no cambia al último Pokémon si puede evitarlo). **No hay ningún handler del plugin exclusivo de `best_skill?`**: en este rango el plugin no añade gates propios; lo único nuevo es el comportamiento de reserva del core.

### Tabla-resumen handler × banda

| Handler/Fix | Gate | 0–15 | 16–31 | 32–47 | 48–99 | 100 |
|---|---|:-:|:-:|:-:|:-:|:-:|
| A, B, D, K, L, M, Q, R, T, N, S, U, W, X, Y | ninguno | ✗ | ✓ | ✓ | ✓ | ✓ |
| E | ninguno | ✗ | ✓ | ✓ | ✓ | ✓ |
| C, F, V | HPAware | ✗ | ✗ | ✓ | ✓ | ✓ |
| H, I, J, P | medium_skill? | ✗ | ✗ | ✓ | ✓ | ✓ |
| O | medium_skill?+HPAware | ✗ | ✗ | ✓ | ✓ | ✓ |
| Fix#11/Mec.1 | ConsiderSwitching | ✗ | ✗ | ✓ | ✓ | ✓ |
| G (efecto útil) | high_skill? efectivo | ✗ | ✗ | ✗ | ✓ | ✓ |
| Mec.2, Fix#13/#13b, Fix#8b | high_skill? | ✗ | ✗ | ✗ | ✓ | ✓ |

*(En 0–15 casi nada corre por falta de `ScoreMoves`. El handler G corre técnicamente desde 16, pero su efecto solo se materializa desde high_skill?.)*

---

## Sección 3 — Huecos conocidos y pendientes

Estado según `PENDIENTES.md`. La cabecera del backlog es “memoria institucional para no perder decisiones ni re-proponer lo ya descartado”. Casi todas las tarjetas #1–#6 quedaron **✅ implementadas y verificadas**; abajo solo lo que sigue realmente abierto, en calibración, en vigilancia o descartado.

### Diferido aún abierto
- **Extensión del guard “activo condenado” de Mec.2** — Hoy ese guard solo actúa con un candidato de relevo ≥100. Extenderlo por debajo de ese umbral “exigiría re-implementar la selección de reserva”. **Diferido** por bajo impacto: es un hueco del core, ortogonal a Mec.2.
- **BUG POTENCIAL #4 — `Unknown ID STRUGGLE`** (`HALLAZGOS_BUGS.md`) — Error logueado (no fatal) durante la *ejecución* de Forcejeo, en un code path distinto al de Encore. **Anotado, sin investigar** (fuera del alcance de la ronda de Handler X). Siguiente paso si se retoma: localizar quién llama a `GameData::Move.get` con el último movimiento y cambiarlo a `try_get`/guard, o registrar `:STRUGGLE`.

### En calibración (#11 — necesita datos de playtesting)
- **`CHOICE_LOCK_DANIO_MINIMO_PCT`** (Handler G) = 10 — marcado *“ajustable; rango razonable 8–10”*.
- **`SWITCH_MEJORA_MINIMA`** (Mec.2) = 15 — *“calibrable 15–25”* (referenciado desde #4).
- **Umbral de KO compartido** — Handler O y Fix#8b/#13 usan `rough_damage >= hp` como “puedo matar”, sin asumir tirada mínima → puede actuar sobre un KO no garantizado. Propuesta en prueba: `rough_damage >= hp * 1.1` o usar el roll mínimo.
- **Penalización por lentitud de Mismo Destino** (deriva de #3): a PS crítico + lento, DB suele desperdiciarse pero aún queda +50; valorar si `DB_PROACTIVO_LENTO_PEN` (−10) debería ser mayor.
- **Lista de constantes de magnitud pendientes** (estimaciones iniciales, sin nota de revisión): boosts E/F (`BOOST_*`), clima H (`CLIMA_BONUS_*`), contacto Q (`CONTACT_*`), habilidades R (`GUTS_/MARVELSCALE_/QUICKFEET_*`), N (`DEFIANT_/COMPETITIVE_*`), S (`UNBURDEN_PENALIZACION`), T (`POISON_HEAL_PENALIZACION`), P (`SUCKER_*`), pivote I/J (`PIVOT_*`).

### Watch-list (vigilancia)
- **#10 — Otros efectos “ya activos / redundantes”** — Resuelto como Handler X + el caso Sustituto de Handler W (8 de 9 candidatos confirmados; Bostezo excluido). Disparador pendiente: **verificación en partida con un entrenador `AntiPredictMoveFailure`**.
- **#12 / Handler Y (absorción por habilidad)** — Verificado, pero **prioridad baja**: solo afecta al subconjunto `ScoreMoves`-sin-`PredictMoveFailure`. Disparador que lo sacaría de vigilancia: que aparezca un entrenador real **sin** `PredictMoveFailure` donde importe (en la práctica casi todos lo llevan, y entonces el core ya lo cubre).

### Descartados (para no re-proponer)
- **#7 — Protección + Orbe (Área 2)** — Descartado por *valor marginal*.
- **#8 — PP Tracker / Item Intelligence** — Descartado: requieren *infraestructura nueva* (seguimiento de PP / inteligencia de objetos no disponible en el scoring actual).

---

*Documento generado a partir de `001_ai_improvements.rb`, `PENDIENTES.md`, `009_AITrainer.rb` y `HALLAZGOS_BUGS.md`, verificando los parches en `022_AI MoveEffects/`. Los números de línea y símbolos son verbatim del código en el estado auditado.*
