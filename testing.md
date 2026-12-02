# 📋 Protocolo de Pruebas y Criterios de Aceptación — AuroraGov

> **Estado:** Borrador / Bosquejo v0.2
> **Proyecto:** AuroraGov — Plataforma de Gobernanza Digital

---

## 1. Objetivo del Protocolo

Definir una estrategia de pruebas sistemática, reproducible y alineada con el código real para **AuroraGov**, estableciendo:

1. **Cómo se prueba técnicamente el software** en sus capas de dominio (CQRS + Event Sourcing), proyecciones (Read Model + Blockchain) y capa web (Phoenix LiveView).
2. **Qué debe ocurrir en el producto (Criterios de Aceptación QA)** para validar y aprobar tanto las funcionalidades implementadas como las que están en ejecución y las planificadas a futuro.

> AuroraGov utiliza **Commanded** como framework CQRS/ES. Las pruebas del núcleo no son CRUD convencionales: se validan **comandos**, **eventos emitidos** y el **estado resultante del agregado**, además de su proyección hacia PostgreSQL y su reflejo reactivo vía `Phoenix.PubSub`.

---

## 2. Arquitectura de Pruebas

```
Suite de Pruebas AuroraGov
├── Capa Dominio (aurora_gov)
│   ├── Pruebas de Comandos (CommandCase + EventStore InMemory)
│   │   ├── Happy Path (comando -> evento -> estado del agregado)
│   │   ├── Validación de Errores y Changesets
│   │   └── Reglas de Negocio y Transiciones de Estado
│   ├── Pruebas de Utilities (ExUnit async)
│   ├── Pruebas de Proyectores y Blockchain (DataCase + Repo)
│   └── Pruebas de Process Managers (ProposalExecutor)
└── Capa Web (aurora_gov_web)
    ├── Pruebas de Controllers y Sesión (ConnCase)
    ├── Pruebas de LiveView (LiveViewTest)
    └── Pruebas de Reactividad PubSub
```

---

## 3. Estado General de Funcionalidades del Producto

Resumen del estado funcional del sistema para orientar prioridades de prueba y criterios de aceptación QA:

| Módulo / Funcionalidad | Estado | Notas / Referencia en Código |
|---|---|---|
| Registro y Autenticación base (`Auth`, `AuthToken`, Login/Register) | Lista | `PersonContext`, `Auth`, `PersonSessionController`, `PersonLoginLive`, `PersonRegisterLive` |
| Gobernanza de OUs (`CreateOU`, `RenameOU`, `UpdateOUGoal`) | Lista | Poderes `org.ou.create`, `org.ou.rename`, `org.ou.update_goal` en `GovPowerContext` |
| Poder organización inicial (`org.rename`) | Abandonada | Reemplazado por `org.ou.rename` y `org.ou.update_goal` |
| Gobernanza de Membresías (`StartMembership`, `PromoteMembership`) | Lista | Poderes `org.membership.start`, `org.membership.promote` |
| Poderes adicionales de miembros (`org.membership.demote`, `org.membership.end`) | Lista | Definidos en el tablero; verificar integración en la rama activa |
| Gobernanza de Roles (`CreateRole`, `AssignRole`, `UnassignRole`, `ArchiveRole`) | Lista | Poderes `org.role.*` en `GovPowerContext` |
| Sistema de Poder y Delegación Dinámica (`UpdatePower`, `Activate/DeactivatePowerDelegation`) | Lista | Agregado `OU`, `PowerProjector`, `PowerDelegationProjector` |
| Refactorización de componentes `gov power` y contexto de poderes | Lista | Macro `AuroraGov.Command` (`gov_command.ex`) y `GovPowerContext` |
| Propuestas y Votación (`CreateProposal`, `ApplyProposalVote`, `ExecuteProposal`, `ConsumeProposal`) | Lista | Agregado `Proposal`, `ProposalExecutor`, `ProposalProjector` |
| Módulo Última Actividad (Timeline Blockchain + filtros "Esta unidad" / "Para mí") | Lista | `LastActivity` y `BlockchainContext` (falta habilitar filtros `ou_id`, `is_visible` y persona en la query de esta rama) |
| Mejoras gráficas Layout, Menú, Modo Oscuro, Notificaciones Web y Ajustes Front Beta | Lista | `Panel`, componentes Mishka/Gov, ocultamiento de enlaces en construcción y responsividad |
| Instalador inicial del sistema | Lista | Ruta `/install` (`PageController.install/2`) y redirección desde `Panel` si no hay OU |
| Flujo de pruebas `mix test` y aislamiento de entorno | Lista | `CommandCase`, `DataCase`, `ConnCase`, `Storage.reset!()` |
| Tests unitarios `OUTree` y tests de integración de comandos | Lista | Cobertura completa de los 17 comandos actuales en `aurora_gov/test/aurora_gov/command/` |
| Plan de pruebas BETA | Lista | Base de validación funcional del producto |
| **Mejoras Login \| AuroraGov 0.2** | En ejecución | Registro de accesos, trazabilidad de acciones y uso de información de actividad |
| **Mejoras Recursos \| AuroraGov 0.2** | En ejecución | Modelo de recursos, flujo de cuentas/transferencias y recursos no fungibles |
| **Actualización Web** | En ejecución | Remover enlace de enjambre en la web |
| **Criterios de aceptación \| AuroraGov 0.2** | En ejecución | Definición de criterios QA actuales y futuros del producto |
| Mejoras de Proyectos (IDs jerárquicos e identificadores manuales) | Pendiente | Extensión del modelo jerárquico para proyectos |
| Integración con Discord | Pendiente | Notificaciones / vinculación con plataforma externa |
| Módulo de Acuerdos (promulgación, derogación y UX/UI) | Pendiente | Título, vigencia, texto y poderes dedicados |
| Mejoras de Tareas (múltiples evaluaciones, descripciones de cierre/abandono/anulación, adjuntos) | Pendiente | Extensión del ciclo de vida de tareas |
| Puntos futuros de Login (expiración de sesiones, correlación a llave de ingreso, IP/dispositivo) | Pendiente | Evolución sobre `AuthToken` y `Blockchain` |

---

## 4. Capas de Prueba Técnica

### 4.1 Pruebas de Comandos (Core)

Cada comando del sistema cuenta con su propio archivo de test que verifica:

| Aspecto | Qué se verifica | Ejemplo |
|---|---|---|
| **Happy Path** | El comando se despacha exitosamente | `assert :ok = dispatch_command(cmd)` |
| **Evento emitido** | Se recibe el evento correcto con los datos esperados | `assert_receive_event(AuroraGov, EventType, fn e -> ... end)` |
| **Estado del Agregado** | El agregado refleja el cambio post-evento | `AuroraGov.aggregate_state(OU, id)` |
| **Casos de error** | Se rechazan operaciones inválidas con error específico | `assert {:error, :atom_descriptivo} = dispatch_command(cmd)` |
| **Changesets** | Validaciones de campos requeridos, formatos y rangos | `CommandModule.new(params)` |

#### Cobertura de Comandos — Gobernanza (`command/gov/`)

| Comando | Archivo de Test | Happy Path | Errores | Reglas de negocio |
|---|---|---|:---:|:---:|
| `CreateOU` | `create_ou_test.exs` | Root + Child | Parent inexistente, Duplicado | Jerarquía padre-hijo |
| `RenameOU` | `rename_ou_test.exs` | Renombrado | OU inexistente, Sin cambios | Longitud `ou_name` (3..30) |
| `UpdateOUGoal` | `update_ou_goal_test.exs` | Actualización | OU inexistente, Sin cambios | — |
| `StartMembership` | `start_membership_test.exs` | Root OU | OU inexistente, No registrado, Duplicado | Membresía padre requerida |
| `PromoteMembership` | `promote_membership_test.exs` | Junior → Regular → Senior | OU inexistente, Sin membresía | Tope máximo de rango |
| `CreateRole` | `create_role_test.exs` | Creación activo | OU inexistente, Duplicado | — |
| `AssignRole` | `assign_role_test.exs` | Asignación a miembro | OU/Rol inexistente, No miembro, Duplicado | Rol archivado |
| `UnassignRole` | `unassign_role_test.exs` | Desasignación | OU/Rol inexistente, No posee rol | — |
| `ArchiveRole` | `archive_role_test.exs` | Archivado | OU/Rol inexistente, Ya archivado | Asignaciones activas |

#### Cobertura de Comandos — General (`command/general/`)

| Comando | Archivo de Test | Happy Path | Errores | Reglas de negocio |
|---|---|---|:---:|:---:|
| `RegisterPerson` | `register_person_test.exs` | Registro + hash Pbkdf2 | ID duplicado | Formato email y min password |
| `UpdatePower` | `update_power_test.exs` | Actualización + timestamp | OU inexistente, No miembro | Bloqueo a rango `junior` |
| `ActivatePowerDelegation` | `activate_power_delegation_test.exs` | Delegación padre → hija | OU inexistente, OU raíz, No miembro padre | No pertenecer a hija, rango en padre |
| `DeactivatePowerDelegation` | `deactivate_power_delegation_test.exs` | Desactivación | OU inexistente | Remoción del `MapSet` |
| `CreateProposal` | `create_proposal_test.exs` | Propuesta + cálculo árbol | OU/Persona inexistente, Duplicado | Rango requerido, votos delegados |
| `ApplyProposalVote` | `apply_proposal_vote_test.exs` | Voto emitido | Propuesta inexistente / inactiva | Estado `:active` requerido |
| `ExecuteProposal` | `execute_proposal_test.exs` | Transición a `:executing` | Score insuficiente, Estado inválido | Cálculo de score por OU |
| `ConsumeProposal` | `consume_proposal_test.exs` | Transición a `:consumed` | Estado distinto a `:executing`, Doble consumo | Registro de resultado/error |

#### Cobertura de Utilidades (`utils/`)

| Módulo | Archivo de Test | Cobertura |
|---|---|---|
| `OUTree` | `ou_tree_test.exs` | `valid_slug?`, `id_valid?`, `get_parent`, `is_root?`, `get_complex_level`, `ou_tree_list`, `join` |

---

### 4.2 Pruebas de Proyectores y Blockchain (Read Model)

> En `Mix.env() == :test`, `AuroraGov.Application.filter_test_children/1` deshabilita `AuroraGov.Projector`, `AuroraGov.Blockchain.Projector` y `AuroraGov.ProcessManagers.ProposalExecutor` para aislar las pruebas de comandos. Para probar proyectores directamente, se debe invocar su función `project/3` o levantar casos dedicados contra `AuroraGov.Projector.Repo`.

Cada proyector debe validar:
1. **Proyección correcta:** inserción o actualización esperada en PostgreSQL.
2. **Señal PubSub:** retorno de `{:ok, {:evento, payload}}` en `:projector_update`.
3. **Encadenamiento hash (Blockchain):** cálculo correcto de `prev_hash` → `hash` SHA-256 y preservación de `correlation_id`, `causation_id`, `ou_id`, `person_id` y `proposal_id`.
4. **Idempotencia:** reproyectar un evento no debe duplicar registros ni romper integridad.

| Proyector | Tabla(s) | Prioridad | Estado |
|---|---|---|:---:|
| `OUProjector` (+ base en `Projector`) | `ou_table` | Alta | Pendiente |
| `MembershipProjector` | `membership_table` | Alta | Pendiente |
| `AuroraGov.Blockchain.Projector` | `gov_blockchain` | Alta | Pendiente |
| `OURoleProjector` | `ou_role_table`, `ou_role_assignment_table` | Media | Pendiente |
| `PowerProjector` | `power_table`, `ou_power_table` | Media | Pendiente |
| `PowerDelegationProjector` | `power_delegation_table` | Media | Pendiente |
| `ProposalProjector` | `proposal_table` | Media | Pendiente |

---

### 4.3 Pruebas de Capa Web (Controllers, Auth y LiveView)

> Actualmente solo existen tests base en `aurora_gov_web/test/aurora_gov_web/controllers/` (`error_html_test.exs`, `error_json_test.exs`).

| Área | Qué validar | Estado |
|---|---|---|
| **Auth / Sesión** | `PersonSessionController`, `PersonLoginLive`, `PersonRegisterLive`, cookies `remember_me`, redirecciones `Auth` | Pendiente |
| **Instalador y Home** | Redirección de `/` a `/app`, redirección a `/install` cuando no existe ninguna OU | Pendiente |
| **LiveView Panel** | Montaje de `Live.Panel`, cambio de módulo (`home`, `members`, `proposals`, `roles`, `power`), modales y paneles laterales | Pendiente |
| **Reactividad PubSub** | `Panel.EventRouter.ProjectorUpdate.handle_event/2` y `send_update/3` hacia componentes | Pendiente |
| **Última actividad** | Paginación (`load_more`), render de eventos y filtros | Pendiente |

---

## 5. Infraestructura y Convenciones de Prueba

### Módulos de Soporte

| Módulo | Propósito | Usado por |
|---|---|---|
| `CommandCase` | Reinicia `:aurora_gov`, abre Sandbox SQL y ejecuta `Storage.reset!()` | Tests de comandos |
| `DataCase` | Sandbox SQL y helpers `errors_on/1` para Ecto | Tests de read model / contextos |
| `ConnCase` | `build_conn/0` y Sandbox SQL para HTTP/LiveView | Tests web |
| `Storage` | Limpia `AuroraGov.EventStore` y trunca tablas de `AuroraGov.Projector.Repo` | Todos (vía cases) |

### Reglas Técnicas del Entorno `:test`

- **Event Store:** en `config/test.exs` se usa `Commanded.EventStore.Adapters.InMemory` con `JsonSerializer` (al deserializar eventos en `assert_receive_event`, los mapas devuelven llaves como átomos y los valores en campos `:string` llegan como strings).
- **Aislamiento:** los tests con `CommandCase` o `DataCase` usan `async: false` porque comparten estado global de agregados y base de datos. Los tests unitarios puros (`OUTreeTest`) usan `async: true`.
- **Convención de escritura:** comentar en español la **intención de negocio** de cada prueba y mantener el orden `describe` → `setup` → `happy path` → `errores` → `reglas de negocio`.

---

## 6. Ejecución y Criterios de Aceptación de PR

### Comandos

```bash
# Correr todos los tests del umbrella (en Windows PowerShell usar mix.bat test)
mix test

# Correr solo tests de dominio (aurora_gov)
cd apps/aurora_gov && mix test

# Correr solo tests web (aurora_gov_web)
cd apps/aurora_gov_web && mix test

# Correr un archivo específico
mix test apps/aurora_gov/test/aurora_gov/command/create_ou_test.exs
```

### Checklist para Pull Requests

- [ ] Toda la suite existente pasa (`mix test` en verde).
- [ ] Todo comando nuevo o modificado incluye su archivo de test en `test/aurora_gov/command/`.
- [ ] Cada comando cubre happy path, casos de error relevantes y reglas de negocio.
- [ ] Todo cambio en proyectores o LiveViews incluye verificación funcional.
- [ ] No se introducen tests flaky ni dependencias externas sin aislamiento.

---

## 7. Criterios de Aceptación QA — Qué debe ocurrir en el software

Esta sección define el **comportamiento funcional esperado** para probar y aprobar el desarrollo como QA en sus tres etapas: funcionalidades **Lista** (implementadas), **En ejecución** (desarrollo actual) y **Pendiente** (futuras).

---

### 7.1 Registro, Autenticación y Mejoras de Login

#### 7.1.1 Registro y Login Base (`Estado: Lista`)

- **✅ Debe ocurrir:**
  - Registro de persona con email válido (`@`), nombre y contraseña (mínimo 6 caracteres); en `PersonRegisterLive`, `person_id` toma el email y redirige a `/persons/log_in`.
  - La contraseña se almacena hasheada con `Pbkdf2` (nunca en texto plano).
  - Login válido (`PersonSessionController`) crea token en `auth_table`, renueva la sesión (anti session-fixation), guarda `:live_socket_id` y redirige a `/app/`.
  - Con `remember_me` activo, se emite la cookie firmada `_aurora_gov_web_auth_remember_me`.
  - Logout (`DELETE /persons/log_out`) elimina el token de `auth_table`, desconecta el LiveSocket y limpia la cookie.
  - Usuario autenticado que visita `/persons/log_in` o `/persons/register` es redirigido a `/app/`.
- **❌ No debe ocurrir:**
  - Registrar un `person_id` duplicado → error `:person_already_exists` / `"ya existe una cuenta con este id"`.
  - Revelar si el usuario existe o no al fallar el login (siempre mostrar `"Invalid id or password"`).
  - Aceptar tokens expirados o revocados tras logout.

#### 7.1.2 Mejoras Login | AuroraGov 0.2 (`Estado: En ejecución`)

**Objetivo:** mejorar la seguridad registrando accesos, habilitando trazabilidad total de acciones y utilizando información de actividad de usuarios.

- **✅ Debe ocurrir (alcance actual):**
  - Todo inicio de sesión (exitoso o fallido) y cierre de sesión queda registrado para auditoría.
  - Toda acción ejecutada por un usuario autenticado (comandos, votos, propuestas, cambios) queda asociada a su `person_id` y metadatos de trazabilidad (`correlation_id` / `causation_id`).
  - La información de actividad de usuarios puede consultarse y utilizarse en vistas/métricas del sistema.
  - Las rutas privadas (`/app/*`) deben exigir sesión autenticada y redirigir al login si no hay sesión *(verificar en código que `live_session :panel` y el scope `/app` apliquen `:require_authenticated_person` / `:ensure_authenticated`)*.
- **❌ No debe ocurrir:**
  - Acciones sensibles ejecutadas sin identificar al autor.
  - Acceso anónimo a vistas operativas privadas cuando la protección esté activa.
  - Exposición de contraseñas, hashes o tokens en registros de actividad o logs.
- **🔮 Puntos futuros (`Estado: Pendiente`):**
  - **Limitar el tiempo de vida de las sesiones:** expiración automática por TTL/inactividad, invalidando el token en base de datos y exigiendo nueva autenticación.
  - **Correlacionar los eventos a la llave de ingreso:** vincular cada evento emitido durante la sesión con el identificador/llave de acceso que la originó.
  - **Registrar información de inicio de sesión:** guardar IP, dispositivo / User-Agent y fecha/hora de acceso, permitiendo listar y revocar sesiones activas.

---

### 7.2 Unidades Organizativas (OUs) (`Estado: Lista`)

- **✅ Debe ocurrir:**
  - **Instalación y creación (`CreateOU`):** si no existe ninguna OU al entrar a `/app`, redirige a `/install`. Permite crear OU raíz o hija (`padre.hija`) bajo un padre existente y `:active`. El slug acepta solo `[a-z0-9_]+`, longitud total ≤ 255 y nombre entre 3 y 30 caracteres.
  - **Renombrar (`RenameOU` — `org.ou.rename`):** cambia `ou_name` (3..30 caracteres) sin alterar `ou_id`, actualiza `Panel.Header` vía PubSub y muestra notificación.
  - **Actualizar objetivo (`UpdateOUGoal` — `org.ou.update_goal`) y descripción:** actualiza `ou_goal` (y descripción cuando aplique), refrescando `Panel.Home` vía PubSub.
- **❌ No debe ocurrir:**
  - Crear hija con padre inexistente (`:uo_parent_not_exists`) o inactivo (`:uo_parent_not_active`), ni crear OU duplicada (`:ou_already_exists`).
  - Renombrar o actualizar objetivo sobre OU inexistente (`:ou_not_exists`), inactiva (`:ou_not_active`), o emitir eventos si el valor no cambió (`:ou_name_unchanged`, `:ou_goal_unchanged`).

---

### 7.3 Membresías (`Estado: Lista`)

- **✅ Debe ocurrir:**
  - **Iniciar (`StartMembership` — `org.membership.start`):** una persona registrada se une a una OU activa con rango inicial `"junior"`. Para una OU hija, debe ser miembro previo del padre.
  - **Promover (`PromoteMembership` — `org.membership.promote`):** avanza linealmente `junior → regular → senior`.
  - **Degradar (`org.membership.demote`):** reduce el estamento (`senior → regular → junior`).
  - **Desvincular (`org.membership.end`):** finaliza la membresía de la persona en la OU y actualiza el listado en UI.
- **❌ No debe ocurrir:**
  - Iniciar membresía en OU inexistente/inactiva, persona no registrada (`:person_not_exists`), duplicada (`:membership_already_active`) o en hija sin membresía padre (`:parent_membership_not_found`).
  - Promover por encima de `"senior"` (`:max_statement_reached`) o a quien no es miembro (`:membership_not_found`).
  - Mantener permisos de un rango o membresía tras ser degradado o desvinculado.

---

### 7.4 Roles (`Estado: Lista`)

- **✅ Debe ocurrir:**
  - **Crear (`CreateRole`):** crea rol `:active` sin asignaciones dentro de la OU.
  - **Asignar (`AssignRole`) / Desasignar (`UnassignRole`):** asigna roles activos a miembros de la OU y los remueve cuando corresponda.
  - **Archivar (`ArchiveRole`):** pasa un rol a `:archived` únicamente si no tiene asignaciones activas.
- **❌ No debe ocurrir:**
  - Duplicar IDs de rol (`:role_already_exists`), asignar a no miembros (`:person_not_member`), asignar duplicados (`:person_already_has_role`), asignar roles archivados (`:role_archived`), desasignar un rol no poseído (`:person_does_not_have_role`) o archivar con asignaciones activas (`:role_has_active_assignments`) o ya archivado (`:role_already_archived`).

---

### 7.5 Sistema de Poder y Delegación Dinámica (`Estado: Lista`)

- **✅ Debe ocurrir:**
  - **Actualizar sensibilidad (`UpdatePower`):** miembros `"regular"` o `"senior"` configuran sensibilidad (`0..100`) para un `power_id`; el proyector recalcula promedio/conteo en `ou_power_table` y notifica por PubSub.
  - **Delegación dinámica (`ActivatePowerDelegation` / `DeactivatePowerDelegation`):** un miembro `"regular"` o `"senior"` del padre que **no** pertenece a la OU hija delega hacia ella. Al crear una propuesta con `proposal_use_delegated: true`, se emiten automáticamente votos delegados (`vote_value: 1`, `vote_type: :delegated`).
- **❌ No debe ocurrir:**
  - Permitir que un `"junior"` actualice poder (`:insufficient_power`), o que alguien fuera de la OU lo haga (`:membership_not_found`).
  - Permitir delegación sobre OU raíz (`:ou_is_root`), cuando la persona ya pertenece a la OU hija (`:user_belongs_to_delegated_ou`), si no es miembro del padre (`:not_member_of_parent_ou`) o si es `"junior"` en el padre (`:insufficient_rank_in_parent_ou`).

---

### 7.6 Propuestas y Votación (`Estado: Lista`)

- **✅ Debe ocurrir:**
  - **Crear (`CreateProposal`):** un miembro `"regular"` o `"senior"` de `proposal_ou_origin` crea una propuesta `:active` hacia `proposal_ou_end`, calculando votantes elegibles (miembros `regular`/`senior` del árbol) y sensibilidad promedio por OU.
  - **Votar (`ApplyProposalVote`):** emite voto `-1`, `0` o `1` mientras la propuesta está `:active`.
  - **Ejecutar (`ExecuteProposal`):** si en cada OU `current_score >= round(sensibilidad / 100 * total_votantes)`, pasa a `:executing` y `ProposalExecutor` despacha el comando propuesto + `ConsumeProposal`.
  - **Consumir (`ConsumeProposal`):** registra resultado (`"success"` / `"failed"` + error) y pasa la propuesta a `:consumed`.
- **❌ No debe ocurrir:**
  - Crear propuestas con rango `"junior"` (`:insufficient_rank`) o ID duplicado (`:proposal_already_exists`).
  - Ejecutar propuestas sin alcanzar el score (`:score_not_met`) o fuera de estado válido (`:proposal_invalid_status`).
  - *(Nota técnica del código actual)*: `ApplyProposalVoteHandler` captura propuestas sin estado `:active` en su primera cláusula devolviendo `{:error, :unexpected_error}` en lugar de `:proposal_not_exists`, y no invoca `Proposal.can_vote?/2`. Debe alinearse antes de cerrar QA de votación.

---

### 7.7 Última Actividad y Blockchain (`Estado: Lista`)

- **✅ Debe ocurrir:**
  - Los eventos relevantes se registran en `gov_blockchain` encadenados con `prev_hash` y `hash` SHA-256 sin saltos de índice.
  - El panel **Última actividad** (`LastActivity`) muestra bloques en orden descendente con paginación infinita (`load_more`) y enlaces directos a propuestas.
  - **Filtro "Esta unidad":** muestra solo eventos cuya `ou_id` pertenezca a la OU actual.
  - **Filtro "Para mí":** muestra solo eventos vinculados a la persona autenticada.
- **❌ No debe ocurrir:**
  - Romper la cadena de hashes (`block.prev_hash == previous_block.hash`).
  - Mostrar eventos de otras OUs o ajenos cuando están activos los filtros correspondientes. *(Nota de código: en `BlockchainContext.list_timeline/2` los filtros de `ou_id` e `is_visible` están comentados y `LastActivity` aún no envía filtro por persona; QA debe verificar su activación).*

---

### 7.8 Sistema de Recursos | AuroraGov 0.2 (`Estado: En ejecución`)

**Objetivo:** estabilizar y corregir el flujo de cuentas y transferencias, además de resolver el modelo de recursos no fungibles.

- **✅ Debe ocurrir:**
  - **Cuentas:** las unidades y/o miembros autorizados cuentan con cuentas asociadas para operar recursos.
  - **Transferencias (fungibles):** validan existencia de origen/destino y saldo suficiente; debitan origen y acreditan destino de forma atómica con trazabilidad en historial/actividad.
  - **Recursos no fungibles:** cada activo tiene identificador único y un único propietario; al transferirse cambia de titular sin duplicarse ni dividirse.
  - **Gobernanza:** las operaciones sometidas a votación solo se ejecutan tras aprobar y consumir la propuesta correspondiente.
- **❌ No debe ocurrir:**
  - Transferencias con montos negativos, cero o superiores al saldo disponible.
  - Transferencias hacia cuentas inexistentes o sin titularidad/permisos.
  - Inconsistencias de saldo por concurrencia o doble titularidad en recursos no fungibles.

---

### 7.9 Interfaz Web, Modo Oscuro, Notificaciones y Actualización Web (`Estado: Lista / En ejecución`)

- **✅ Debe ocurrir:**
  - Actualización en tiempo real de componentes vía `PubSub` (`projector_update`) sin recargar la página.
  - **Modo oscuro:** contraste legible y estilos consistentes en paneles, modales, tablas y formularios.
  - **Notificaciones web:** mensajes claros y no bloqueantes ante eventos relevantes.
  - **Responsividad y Beta:** navegación limpia sin enlaces rotos o en construcción, adaptable a desktop y móvil.
  - **Actualización Web (`En ejecución`):** eliminación completa de enlaces referentes a "enjambre".
- **❌ No debe ocurrir:**
  - Errores 500, caídas de LiveView, enlaces 404 en barra lateral o información desactualizada tras ejecutar acciones.

---

### 7.10 Funcionalidades Futuras / Pendientes (`Estado: Pendiente`)

#### 7.10.1 Mejoras de Proyectos
- **✅ Debe ocurrir:** identificadores jerárquicos compatibles con el árbol organizacional; posibilidad de ingresar identificadores manuales validando formato, unicidad y existencia/actividad del padre.
- **❌ No debe ocurrir:** aceptar identificadores manuales duplicados, con caracteres inválidos o que rompan la jerarquía.

#### 7.10.2 Módulo de Acuerdos
- **✅ Debe ocurrir:** campos obligatorios (**Título**, **Fecha de validez/inicio**, **Fecha de finalización**, **Texto**); poderes dedicados para **promulgar acuerdo** y **derogar acuerdo**; vista UX/UI clara para consultar acuerdos vigentes, próximos, vencidos y derogados.
- **❌ No debe ocurrir:** acuerdos con fecha de fin anterior a la de inicio, campos vacíos, derogación de acuerdos inexistentes/ya derogados, o acuerdos derogados mostrados como vigentes.

#### 7.10.3 Mejoras de Tareas
- **✅ Debe ocurrir:** soporte de **múltiples evaluaciones** conservando historial; campos de **descripción al completar, abandonar y anular** una tarea; carga y consulta de **adjuntos al completar** la tarea.
- **❌ No debe ocurrir:** transiciones inválidas sobre tareas anuladas/completadas, pérdida de adjuntos o acceso no autorizado/sin validación de tamaño o formato.

#### 7.10.4 Integración con Discord
- **✅ Debe ocurrir:** configuración segura de tokens/webhooks; envío asíncrono de notificaciones ante eventos configurados de gobernanza sin bloquear la operación principal.
- **❌ No debe ocurrir:** fallos o timeouts de Discord bloqueando/revirtiendo comandos en AuroraGov, ni exposición de secretos en logs o UI.

---

## 8. Escenario QA de Integración Completo (Flujo End-to-End)

```
 ESCENARIO: "Ciclo completo de gobernanza en AuroraGov"
 ══════════════════════════════════════════════════════════════════

 1. Instalación y Registro
    └─ ✅ Sin OUs creadas redirige a /install; usuario se registra con email y contraseña hasheada.

 2. Autenticación y Trazabilidad
    └─ ✅ Usuario inicia sesión → token persistido → acciones posteriores asociadas a su person_id.

 3. Estructura Organizacional
    └─ ✅ Se crea OU raíz ("org") y OU hija ("org.area_financiera"); se renombra y actualiza objetivo.

 4. Membresías y Roles
    └─ ✅ Usuario inicia membresía (junior) → asciende a regular/senior → se crea, asigna, desasigna y archiva rol.

 5. Poder y Delegación Dinámica
    └─ ✅ Miembro regular/senior ajusta sensibilidad de poder; miembro en padre delega hacia OU hija donde no participa.

 6. Propuesta, Votación, Ejecución y Consumo
    └─ ✅ Se crea propuesta (incluyendo votos delegados si aplica) → se vota → alcanza score → se ejecuta y consume.

 7. Recursos (En ejecución)
    └─ ✅ Cuentas reflejan saldos/activos; transferencias fungibles y no fungibles mantienen atomicidad y titularidad única.

 8. Proyectores, Última Actividad y UI
    └─ ✅ Read model actualizado → bloque encadenado en gov_blockchain → filtros y componentes LiveView actualizados vía PubSub.
```

---

## 9. Métricas de Seguimiento

| Métrica | Meta sugerida | Estado actual en código |
|---|---|---|
| Cobertura de comandos con test | 100% | **100% (17/17 comandos)** |
| Tests por comando (promedio) | ≥ 3 | ~3.6 |
| Cobertura de utilidades (`OUTree`) | 100% | **100%** |
| Tests de proyectores / blockchain | ≥ 1 por proyector | 0% (Pendiente) |
| Tests web funcionales (Auth + LiveView) | ≥ 1 por flujo crítico | 0% (Pendiente) |

---