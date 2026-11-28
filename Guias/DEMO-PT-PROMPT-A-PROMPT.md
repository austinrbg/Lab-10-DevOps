# Demo de Packet Tracer con Claude Desktop / OpenCode — “Sede Semestral”

> **Material docente, para mostrar en vivo; sin entrega para los estudiantes.**
> Probado el 25-11-2026 con Packet Tracer 9.0.1 y `pktctl` desde OpenCode.
> La idea: en 12 prompts se arma una sede con **VLSM, DHCP, rutas estáticas,
> DNS y HTTP**, y se muestra dónde vive cada tema del semestral.

## 0. Lo que se va a ver

```text
PC-Ventas .2/26 ── R-Sede ──(WAN /30)── R-Sucursal ── PC-Soporte .66/27
                    .1        .113  .114     .65
                                               └── SRV-Tienda .98/28 (DNS + HTTP)
```

| Segmento | Hosts | Subred | Máscara | Gateway | Rango útil | Broadcast |
|----------|------:|--------|---------|---------|------------|-----------|
| Ventas | 50 | `192.168.50.0/26` | `255.255.255.192` | `.1` | `.2 – .62` | `.63` |
| Soporte | 25 | `192.168.50.64/27` | `255.255.255.224` | `.65` | `.66 – .94` | `.95` |
| Servidores | 10 | `192.168.50.96/28` | `255.255.255.240` | `.97` | `.98 – .110` | `.111` |
| WAN | 2 | `192.168.50.112/30` | `255.255.255.252` | — | `.113 – .114` | `.115` |

Orden de asignación: **del más grande al más pequeño**, para que no haya solapes.

## 1. Cómo usar esta guía en cada cliente

- **Claude Desktop:** abre un chat con el MCP de Packet Tracer activo. Las
  herramientas suelen aparecer como `mcp__pktctl__*`; si no están, actívalas en
  la configuración de MCP del cliente. Pega un prompt, espera la respuesta y
  recién entonces pega el siguiente.
- **OpenCode:** pega el mismo prompt en la sesión del proyecto. Aquí `pktctl`
  se llama desde Code Mode (`execute`) como `tools.pktctl.<nombre>`. Es la
  variante con la que se probó esta guía.
- Los prompts están escritos en lenguaje natural (“usa pktctl para…”), así que
  sirven en los dos clientes sin cambiar el texto.

> Si el primer prompt dice que Packet Tracer no responde, usa el prompt de
> rescate del final de esta sección antes de seguir.

**Prompt de rescate (solo si `status` dice `connected: false`):**

```text
Packet Tracer no responde por pktctl: arranca `packettracer` en segundo plano,
espera unos segundos y vuelve a llamar a `status`. Si el problema es que el app
id fue rechazado, sigue los pasos de `setup_exapp` y dime cuáles son.
```

---

## 2. Prompts, uno por uno

### Prompt 1 — Comprobar y limpiar

```text
Usa pktctl: comprueba `status`. Si está conectado, crea una red vacía con
`new_network` y dime la versión de Packet Tracer y cuántos dispositivos hay.
```

**Salida observada:** `connected: true`, `pt_version: 9.0.1.0858`, `devices: 0`.

---

### Prompt 2 — Calcular el subneteo

```text
Calcula la VLSM de 192.168.50.0/24 para: Ventas 50 hosts, Soporte 25 hosts,
Servidores 10 hosts y enlace WAN 2 hosts. Muestra una tabla con subred,
máscara, gateway, rango utilizable y broadcast, ordenada de mayor a menor.
No toques Packet Tracer todavía.
```

**Salida esperada:** la tabla de la sección 0. Es el momento de explicar por qué
`/26` va primero y por qué el WAN es `/30`.

---

### Prompt 3 — Los cinco dispositivos

```text
Con `add_device`, agrega estos dispositivos en el lienzo:
- PC-PT `PC-Ventas` en (100, 80)
- 2911 `R-Sede` en (350, 180)
- 2911 `R-Sucursal` en (750, 180)
- PC-PT `PC-Soporte` en (950, 80)
- Server-PT `SRV-Tienda` en (950, 300)
Confirma los nombres y posiciones.
```

**Salida observada:** los cinco dispositivos con esos nombres.

---

### Prompt 4 — Cableado y etiquetas

```text
Cablea con `connect`:
1. PC-Ventas FastEthernet0 ↔ R-Sede GigabitEthernet0/0
2. R-Sede GigabitEthernet0/1 ↔ R-Sucursal GigabitEthernet0/0
3. R-Sucursal GigabitEthernet0/1 ↔ PC-Soporte FastEthernet0
4. R-Sucursal GigabitEthernet0/2 ↔ SRV-Tienda FastEthernet0

Luego pon notas en el lienzo con las cuatro subredes y sus gateways.
```

**Salida observada:** 4 enlaces (pktctl elige cable `cross` entre dispositivos
de la misma capa) y 4 notas.

---

### Prompt 5 — R-Sede: interfaces y DHCP

```text
Configura `R-Sede` con `configure_ios`, una interfaz por llamada:
- GigabitEthernet0/0: 192.168.50.1 255.255.255.192 + no shutdown
- GigabitEthernet0/1: 192.168.50.113 255.255.255.252 + no shutdown

Después, en otra llamada, configura el DHCP:
ip dhcp excluded-address 192.168.50.1
ip dhcp pool VENTAS
network 192.168.50.0 255.255.255.192
default-router 192.168.50.1
dns-server 192.168.50.98
exit

Guarda la configuración al final.
```

**Salida observada:** `3/3`, `3/3` y `5/5` comandos aplicados sin errores.

> **Importante:** si pones dos `interface ...` en la misma llamada, `configure_ios`
> se detiene en el segundo. Una interfaz por llamada. Y el `exit` del pool
> evita que la siguiente orden se ejecute todavía dentro del modo DHCP.

---

### Prompt 6 — R-Sucursal: interfaces, DHCP y ruta de ida

```text
Configura `R-Sucursal` con `configure_ios`, una interfaz por llamada:
- GigabitEthernet0/0: 192.168.50.114 255.255.255.252 + no shutdown
- GigabitEthernet0/1: 192.168.50.65 255.255.255.224 + no shutdown
- GigabitEthernet0/2: 192.168.50.97 255.255.255.240 + no shutdown

Luego, en otra llamada, el DHCP de Soporte:
ip dhcp excluded-address 192.168.50.65
ip dhcp pool SOPORTE
network 192.168.50.64 255.255.255.224
default-router 192.168.50.65
dns-server 192.168.50.98
exit

Y en una llamada aparte la ruta:
ip route 192.168.50.0 255.255.255.192 192.168.50.113

Guarda la configuración.
```

**Salida observada:** todas las llamadas `completed: true`. Aquí el enlace WAN
levanta (`protocol up`) y las rutas que parecían “perdidas” empiezan a instalarse.

---

### Prompt 7 — R-Sede: rutas de vuelta

```text
En `R-Sede`, en una sola llamada aparte, añade:
ip route 192.168.50.64 255.255.255.224 192.168.50.114
ip route 192.168.50.96 255.255.255.240 192.168.50.114

Guarda y comprueba con `run_cli` el comando `show ip route static` en ambos routers.
```

**Salida observada:**

```text
R-Sede:     S 192.168.50.64/27 [1/0] via 192.168.50.114
            S 192.168.50.96/28 [1/0] via 192.168.50.114
R-Sucursal: S 192.168.50.0/26  [1/0] via 192.168.50.113
```

> Si se ejecuta `show ip route static` antes de levantar el otro router, las
> rutas están en el `running-config` pero no en la tabla: el next-hop aún no es
> alcanzable. No es un error de tecleo.

---

### Prompt 8 — Hosts, servidor y servicios

```text
Con `configure_host`:
- PC-Ventas y PC-Soporte: DHCP.
- SRV-Tienda: estático 192.168.50.98 / 255.255.255.240, gateway 192.168.50.97,
  DNS 192.168.50.98.

En SRV-Tienda deja el servicio DNS APAGADO, enciende HTTP y escribe el
index.html con el título "TiendaYA · Sede Semestral" y una línea que diga
"VLSM 192.168.50.0/24 · DHCP · rutas estáticas · DNS".

Llama a `fast_forward` dos veces.
```

**Salida observada:** `PC-Ventas → 192.168.50.2/26`,
`PC-Soporte → 192.168.50.66/27`, `SRV-Tienda → 192.168.50.98/28`.

---

### Prompt 9 — La red funciona (antes del DNS)

```text
Verifica y resume en tres líneas:
1. `ipconfig /all` en PC-Ventas (muestra IP, gateway y DNS).
2. Ping de PC-Ventas a 192.168.50.66 y a 192.168.50.98.
3. Ping inverso de PC-Soporte a 192.168.50.2.
```

**Salida observada:** 3/3 respuestas en cada ping, `TTL=126` (dos routers de por
medio). Si el primer paquete se pierde, pide otro `fast_forward` y repite: es
ARP todavía no resuelto, no falta una ruta.

**Frase para decir:** *“Aquí ya hay subneteo, DHCP y enrutamiento. Todo eso es
el Avance 1 y 2 del semestral.”*

---

### Prompt 10 — El nombre no existe (y luego sí)

```text
Demuestra el fallo del nombre:
1. Ejecuta `nslookup tienda.utp.local` desde PC-Ventas con el DNS apagado.
2. Activa DNS en SRV-Tienda con el registro A
   `tienda.utp.local → 192.168.50.98`.
3. Repite el `nslookup` y abre `http://tienda.utp.local` con `browse_web`.
```

**Salida observada:**

```text
Antes:  DNS request timed out. (timeout was 15000 ms)
Después: nslookup ok → browse_web status "ok", server 192.168.50.98
         texto: "TiendaYA · Sede Semestral / VLSM 192.168.50.0/24 ..."
```

> Para el “antes” usa `nslookup`, no `browse_web`: si el nombre no resuelve,
> `browse_web` devuelve error en lugar de una respuesta bonita.

**Frase para decir:** *“No cambié la red ni el código: cambié una entrada de
DNS. Es el mismo problema del caso del despliegue invisible.”*

---

### Prompt 11 — Verlo por dentro

```text
Muestra el recorrido en Simulation:
1. `simulation_mode(true)`.
2. `add_pdu` de PC-Ventas a SRV-Tienda.
3. Avanza con `simulation_step` hasta ver `accepted` en PC-Ventas.
4. Lista `list_simulation_events` filtrando solo protocolo ICMP.
Di en voz alta la secuencia de saltos.
```

**Salida observada:** eventos ICMP en este orden:

```text
PC-Ventas → R-Sede → R-Sucursal → SRV-Tienda → R-Sucursal → R-Sede → PC-Ventas (accepted)
```

En los detalles de cada evento se ven las decisiones de capa 2 y 3: gateway,
tabla CEF, ARP y TTL. Ahí se conecta con la teoría de OSI del curso.

---

### Prompt 12 — Guardar y cerrar

```text
Guarda el escenario con `save_network` en
/tmp/opencode/caso-semestral-vlsm.pkt y toma una captura con `screenshot` en
/tmp/opencode/caso-semestral-vlsm.png. Dime los caminos y el tamaño del .pkt.
```

**Salida observada:** `.pkt` de 59.836 bytes y captura guardada en `/tmp`.

---

## 3. Tres preguntas para el público al terminar

1. ¿Por qué el ping al servidor funcionó **antes** de crear el registro DNS?
   *(IP es capa 3; el nombre es capa 7.)*
2. ¿Qué pasaría si borro la ruta estática en `R-Sede`? *(Ventas no llega a
   Soporte: el ping sale pero no vuelve.)*
3. ¿Por qué el DHCP entregó `.2` y `.66`, y no `.1` y `.65`? *(Por el
   `excluded-address`: esas IP son los gateways.)*

## 4. Problemas reales encontrados al probar

| Síntoma | Causa | Salida |
|---------|-------|--------|
| `configure_ios` se detiene en el segundo `interface ...` | No vuelve al modo global | Una interfaz por llamada |
| `ip route` da `% Invalid input` justo después del pool | Sigue dentro de `ip dhcp pool` | `exit` al terminar el pool, o rutas en otra llamada |
| El primer ping pierde un paquete | ARP aún no resuelto | Otro `fast_forward` y repetir |
| `show ip route` no muestra las estáticas | Next-hop no alcanzable porque el WAN aún está caído | Configurar el otro router y volver a mirar |
| `browse_web` devuelve error con el DNS apagado | El nombre no resuelve | Usar `nslookup` para el “antes” |
| `status` dice `connected: false` | Packet Tracer cerrado o app id no registrado | Prompt de rescate de la sección 1 |

## 5. Para repetir la demo

```text
Usa pktctl: `new_network` y vuelve al Prompt 3 de esta guía. No hace falta
reiniciar Packet Tracer.
```

// Ponytail: los archivos quedan en `/tmp`, no en el repositorio.
