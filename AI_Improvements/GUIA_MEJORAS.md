# Guía de mejoras de la IA — en lenguaje sencillo

Esta guía explica, sin tecnicismos, qué hace el plugin de mejoras de IA en la práctica: qué cosas hacía mal la IA del juego antes y cómo se comporta ahora en batalla. Está pensada para cualquier creador de fangame, sepa programar o no.

**Sobre el nivel del entrenador.** Cada mejora indica *cuándo la notarás*. En el juego, cada entrenador tiene un "nivel de IA": los Pokémon salvajes son los más torpes, los entrenadores normales son intermedios, y los rivales importantes (Líderes de Gimnasio, Alto Mando, Campeón) son los más listos. Muchas mejoras funcionan con **cualquier entrenador**; otras solo se activan con entrenadores de **nivel medio** o de **nivel alto**. Los Pokémon salvajes casi no aprovechan nada de esto (su IA es demasiado básica).

---

## 1. Movimientos inútiles que la IA ya no repite

### La IA ya no intenta envenenar o dormir a un rival que ya tiene un estado
**El problema:** la IA lanzaba, por ejemplo, Tóxico contra un Pokémon que ya estaba paralizado, desperdiciando el turno (un Pokémon solo puede tener un estado principal a la vez).
**La mejora:** ahora reconoce que el rival ya está "ocupado" con un estado y no malgasta el movimiento.
**Cuándo lo notarás:** con cualquier entrenador.

### La IA ya no repite trampas que ya están puestas del todo
**El problema:** volvía a usar Púas o Trampa Rocas aunque el campo rival ya estuviera lleno de esas trampas, sin efecto alguno.
**La mejora:** deja de poner trampas cuando ya están al máximo (Púas al triple, Púas Tóxicas al doble, o si Trampa Rocas / Red Viscosa ya están colocadas).
**Cuándo lo notarás:** con cualquier entrenador.

### La IA ya no vuelve a sembrar con Drenadoras a un rival ya sembrado
**El problema:** usaba Drenadoras contra un Pokémon que ya tenía las semillas puestas, perdiendo el turno.
**La mejora:** reconoce que el rival ya está sembrado y elige otra cosa.
**Cuándo lo notarás:** con cualquier entrenador.

### La IA ya no repite pantallas ni apoyos de equipo que ya están activos
**El problema:** volvía a usar Reflejo, Pantalla Luz, Viento Afín, Velo Sagrado, Neblina o Sustituto aunque el efecto ya estuviera en marcha, tirando el turno.
**La mejora:** no repite un efecto de equipo o de campo que ya está activo.
**Cuándo lo notarás:** con cualquier entrenador.

### La IA ya no repite trucos que solo funcionan una vez sobre el rival
**El problema:** insistía con Deshabilitación, Otra Vez, Mofa, Tormento, Anticura, Embargo o Maldición (de tipo Fantasma) contra un rival que ya estaba bajo ese efecto.
**La mejora:** reconoce que el efecto ya está puesto en el rival y no lo repite.
**Cuándo lo notarás:** con cualquier entrenador.

### La IA ya no ataca con un tipo que el rival absorbe por su habilidad
**El problema:** lanzaba un ataque de Agua contra un Pokémon con Absorbe Agua (o Fuego contra Absorbe Fuego, Eléctrico contra Pararrayos, etc.), curándolo en vez de dañarlo, porque creía que iba a hacer daño.
**La mejora:** detecta que la habilidad del rival anula o absorbe ese tipo de ataque y no lo usa.
**Cuándo lo notarás:** con cualquier entrenador.

### La IA ya no usa Falso Tortazo fuera del primer turno
**El problema:** intentaba usar Falso Tortazo (que solo funciona el primer turno que un Pokémon está en el campo) en turnos posteriores, cuando siempre falla.
**La mejora:** solo lo considera en el turno en que acaba de salir.
**Cuándo lo notarás:** con cualquier entrenador.

### Ajuste fino con estados residuales
Además, la IA evita apilar un segundo estado de "daño por turnos" cuando el rival ya sufre Drenadoras y quemadura/veneno a la vez, porque aporta muy poco. *(Detalle menor.)*

---

## 2. Mejores decisiones al atacar

### La IA ya no envenena ni quema a un rival que está a punto de caer
**El problema:** gastaba el turno poniendo veneno o quemadura a un Pokémon con muy poca vida, que iba a caer antes de que el estado hiciera efecto.
**La mejora:** si al rival le queda muy poca vida, prefiere rematarlo atacando en vez de darle un estado.
**Cuándo lo notarás:** con entrenadores de nivel medio hacia arriba.

### La IA ya no se sobre-potencia sin necesidad
**El problema:** seguía usando Danza Espada u otros aumentos de estadísticas aunque ya estuviera muy potenciada, cuando ya no ganaba casi nada.
**La mejora:** deja de subirse las estadísticas cuando ya las tiene muy altas.
**Cuándo lo notarás:** con cualquier entrenador.

### La IA aprovecha mejor los momentos buenos para potenciarse
**El problema:** no tenía ningún incentivo para prepararse (potenciarse) aunque la situación fuera ideal.
**La mejora:** cuando está sana, es más rápida que el rival o el rival está débil, valora más usar un aumento de estadísticas para tomar ventaja.
**Cuándo lo notarás:** con entrenadores de nivel medio hacia arriba.

### La IA reacciona cuando se queda "atascada" con un movimiento inútil
**El problema:** si llevaba un objeto que la obliga a repetir siempre el mismo movimiento (tipo banda/gafas de elección) y ese movimiento apenas hacía daño, repetía ese ataque inútil una y otra vez sin plantearse cambiar.
**La mejora:** reconoce que está atascada con un ataque que no sirve y opta por cambiar de Pokémon.
**Cuándo lo notarás:** con entrenadores de alto nivel (los rivales más duros).

### La IA valora el clima según el equipo que tiene detrás
**El problema:** al decidir si montar sol, lluvia, etc., solo miraba al Pokémon activo, ignorando que en el banquillo tenía otros que se benefician muchísimo de ese clima.
**La mejora:** valora más poner un clima si tiene Pokémon en reserva cuyas habilidades lo aprovechan.
**Cuándo lo notarás:** con entrenadores de nivel medio hacia arriba.

### La IA no regala estados a rivales que van a cambiar
**El problema:** ponía un estado de larga duración a un rival que claramente iba a salir del campo (porque conoce movimientos de cambio rápido como U-turn o Voltiocambio), y el estado se iba con él.
**La mejora:** si el rival puede pivotar y llevarse el estado, la IA lo tiene menos en cuenta.
**Cuándo lo notarás:** con entrenadores de nivel medio hacia arriba.

### La IA valora más las trampas contra rivales que cambian mucho
**El problema:** daba el mismo valor a poner trampas de entrada aunque enfrente hubiera un equipo que cambia de Pokémon constantemente (donde las trampas son mucho más útiles).
**La mejora:** sube la prioridad de las trampas cuando el rival tiende a pivotar.
**Cuándo lo notarás:** con entrenadores de nivel medio hacia arriba.

### La IA usa Mismo Destino como sacrificio inteligente
**El problema:** nunca usaba Mismo Destino de forma proactiva para llevarse al rival por delante cuando estaba a punto de caer.
**La mejora:** cuando va a morir y le conviene, usa Mismo Destino para arrastrar al rival (y aún mejor si va a actuar primero); si en cambio puede ganar rematando, prefiere atacar.
**Cuándo lo notarás:** con entrenadores de nivel medio hacia arriba.

### La IA tiene cuidado con Golpe Bajo
**El problema:** usaba Golpe Bajo sin valorar el riesgo, aunque el rival tuviera muchas probabilidades de usar un movimiento de estado o Protección (casos en los que Golpe Bajo falla).
**La mejora:** penaliza usar Golpe Bajo cuando el rival tiene muchos movimientos de estado o puede protegerse.
**Cuándo lo notarás:** con entrenadores de nivel medio hacia arriba.

### La IA evita golpear por contacto a habilidades que castigan
**El problema:** atacaba cuerpo a cuerpo (movimientos de contacto) a rivales con habilidades como Piel Tosca, Cuerpo Llama, Electricidad Estática, Punto Tóxico, Baba, Gran Encanto o Efecto Espora, comiéndose el daño de rebote o los estados.
**La mejora:** tiene en cuenta esas habilidades de represalia y prefiere otros ataques (respetando excepciones como Rompemoldes o Alargamiento).
**Cuándo lo notarás:** con cualquier entrenador.

### La IA no le da estados a rivales que se hacen más fuertes con ellos
**El problema:** envenenaba o paralizaba a Pokémon con Agallas, Escama Especial o Pies Rápidos, ¡que precisamente mejoran cuando tienen un estado!
**La mejora:** evita poner estados a esos rivales.
**Cuándo lo notarás:** con cualquier entrenador.

### La IA no envenena a Pokémon con Antídoto
**El problema:** envenenaba a rivales con la habilidad Antídoto, que convierte el veneno en curación, ayudándolos en vez de dañarlos.
**La mejora:** reconoce Antídoto y no los envenena.
**Cuándo lo notarás:** con cualquier entrenador.

### La IA no baja estadísticas a rivales que lo agradecen
**El problema:** usaba movimientos que bajan estadísticas contra Pokémon con Competitividad o Tenacidad, que responden subiéndose las suyas de golpe.
**La mejora:** evita bajar estadísticas a esos rivales.
**Cuándo lo notarás:** con cualquier entrenador.

### La IA no le quita el objeto a Pokémon con Ligereza
**El problema:** usaba Desarme, Incinerar o Trapicheo contra un rival con Ligereza, cuya velocidad se duplica precisamente al perder el objeto.
**La mejora:** evita quitarle el objeto a esos rivales.
**Cuándo lo notarás:** con cualquier entrenador.

### La IA juega con cuidado contra habilidades que se hacen "bola de nieve"
**El problema:** trataba igual que a cualquier rival a Pokémon con Fuerza Bruta, Cambio Bestia o similares, que se potencian cada vez que debilitan a alguien y pueden barrer el equipo.
**La mejora:** prioriza rematarlos de un golpe, evita dejarlos vivos y peligrosos, y tiene más cuidado cuando ya están potenciados.
**Cuándo lo notarás:** con entrenadores de nivel medio hacia arriba.

---

## 3. Mejores decisiones al cambiar de Pokémon

### La IA ya no cambia de Pokémon como una loca
**El problema:** en ciertas situaciones cambiaba de Pokémon aunque su entrenador no debería hacerlo, y a veces entraba en un bucle absurdo cambiando ida y vuelta entre dos Pokémon defensivos (por ejemplo un muro rosa y un muro veneno) turno tras turno.
**La mejora:** respeta cuándo un entrenador debe o no cambiar, y evita el "ping-pong" de estar cambiando sin parar entre dos Pokémon.
**Cuándo lo notarás:** con entrenadores de nivel medio hacia arriba.

### La IA solo cambia si el relevo es claramente mejor
**El problema:** cambiaba a otro Pokémon en cuanto encontraba uno "un poquito" mejor, aunque la diferencia fuera mínima, quedándose atrapada en cambios constantes entre Pokémon parecidos.
**La mejora:** solo hace el cambio si el Pokémon que entra es netamente mejor que el que está luchando (comparándolos de forma justa); si el que está fuera está condenado igualmente, cambia sin dudarlo.
**Cuándo lo notarás:** con entrenadores de alto nivel.

---

## 4. Mejor uso de objetos

### La IA ya no malgasta pociones en Pokémon que van a caer igual
**El problema:** usaba Restaurar Todo o Poción Máxima en un Pokémon que iba a ser debilitado ese mismo turno de todas formas, tirando el objeto.
**La mejora:** si curar no evita la derrota de ese Pokémon (porque el rival lo va a noquear igual), prefiere atacar en vez de gastar el objeto.
**Cuándo lo notarás:** con entrenadores de alto nivel.

---

## 5. Mega-evolución más inteligente

### La IA guarda la mega-evolución para cuando de verdad hace falta
**El problema:** mega-evolucionaba en cuanto podía, aunque no cambiara nada ese turno, gastando la única mega-evolución del combate por nada.
**La mejora:** si ya es más rápida que el rival y va a noquearlo igual sin mega-evolucionar, se guarda la mega para más adelante.
**Cuándo lo notarás:** con entrenadores de alto nivel.

### La IA aprovecha bien las megas que cambian de tipo o crean sol
**El problema:** al elegir el ataque, la IA "veía" al Pokémon aún en su forma normal, así que no aprovechaba lo que le va a dar la mega-evolución. Por ejemplo, con la mega de Feraligatr (que vuelve sus ataques Normal de tipo Dragón) no valoraba correctamente esos golpes; y con la mega de Meganium (que crea sol permanente) no aprovechaba los ataques de Fuego ni el Rayo Solar sin carga.
**La mejora:** cuando va a mega-evolucionar ese turno, valora los ataques teniendo en cuenta el tipo o el clima que la mega le va a dar.
**Cuándo lo notarás:** con cualquier entrenador (en los combates donde use esas megas concretas).

---

## 6. Correcciones de bugs graves

### Ya no se cuelga el juego con Púas o Púas Tóxicas al máximo
**El problema:** en ciertos casos, cuando la IA valoraba poner Púas o Púas Tóxicas ya al máximo, el juego podía dar un error interno que estropeaba la decisión.
**La mejora:** se corrigió directamente para que eso ya no ocurra.
**Cuándo lo notarás:** con cualquier entrenador (es una corrección de estabilidad, no la "verás", simplemente ya no falla).

### Ya no se cierra el combate por un fallo con Otra Vez
**El problema:** había un error que **cerraba el combate entero** cuando un Pokémon rápido intentaba usar Otra Vez en el primer turno (cuando el objetivo aún no había hecho nada) o contra un rival que había usado Forcejeo. Era un cierre completo, no un simple desperdicio de turno.
**La mejora:** se corrigió directamente para que la IA maneje esos casos sin bloquear el combate.
**Cuándo lo notarás:** con cualquier entrenador (corrección de estabilidad crítica).

---

*Para el detalle técnico (nombres internos, condiciones exactas, valores de ajuste y estado del desarrollo), consulta `ESTADO_PLUGIN.md`.*
