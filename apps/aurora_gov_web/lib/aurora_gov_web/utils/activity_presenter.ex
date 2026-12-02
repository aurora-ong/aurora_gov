defmodule AuroraGov.Web.Utils.ActivityPresenter do
  @moduledoc """
  Formatea bloques hidratados de `gov_blockchain` para el timeline de actividad,
  generando descripciones ricas en español, etiquetas legibles, íconos por dominio,
  enlaces navegables y trazabilidad a la propuesta de origen.
  """

  alias AuroraGov.Context.GovPowerContext

  alias AuroraGov.Event.{
    PersonRegistered,
    OUCreated,
    OURenamed,
    OUGoalUpdated,
    OUAvatarUpdated,
    MembershipStarted,
    MembershipPromoted,
    MembershipDemoted,
    MembershipRevoked,
    PowerUpdated,
    PowerDelegationActivated,
    PowerDelegationDeactivated,
    ProposalCreated,
    VoteEmited,
    ProposalExecuted,
    ProposalConsumed,
    OURoleCreated,
    OURoleAssigned,
    OURoleUnassigned,
    OURoleArchived,
    ProjectCreated,
    ProjectUpdated,
    ProjectArchived,
    ProjectTransferred,
    TaskCreated,
    TaskUpdated,
    TaskAssigned,
    TaskCompleted,
    TaskAbandoned,
    TaskCancelled,
    TaskEvaluated,
    ResourceCreated,
    ResourceUpdated,
    LedgerCreated,
    TransactionRecorded,
    UserLoggedIn
  }

  alias AuroraGov.Projector.Model.{
    Person,
    OU,
    Proposal,
    OURole,
    Project,
    Task,
    Resource,
    Ledger
  }

  @doc """
  Retorna un mapa de presentación para un bloque hidratado:
  `%{description, label, icon, accent_class, icon_class, link, ou_name, proposal_ref}`
  """
  def present(block, current_ou_id \\ nil) do
    context_ou = block.ou_id || current_ou_id
    style = event_style(block.data)

    %{
      description: build_description(block),
      label: event_label(block),
      icon: style.icon,
      accent_class: style.accent,
      icon_class: style.icon_bg,
      link: build_link(block, context_ou),
      ou_name: ou_display_name(block.ou, block.ou_id),
      proposal_ref: build_proposal_ref(block, context_ou)
    }
  end

  # ===========================================================================
  # 1. Descripciones ricas en español
  # ===========================================================================

  # --- Personas ---
  defp build_description(%{data: %PersonRegistered{person_name: name}}) do
    "#{name} se registró en la plataforma."
  end

  # --- Unidades Organizacionales ---
  defp build_description(%{data: %OUCreated{ou_id: ou_id, ou_name: name}}) do
    "Se creó la unidad «#{name}» (#{ou_id})."
  end

  defp build_description(%{data: %OURenamed{ou_name: name, ou_id: ou_id}}) do
    "La unidad #{ou_id} fue renombrada a «#{name}»."
  end

  defp build_description(%{data: %OUGoalUpdated{}} = block) do
    "Se actualizó el objetivo de #{ou_label(block)}."
  end

  defp build_description(%{data: %OUAvatarUpdated{}} = block) do
    "Se actualizó el avatar de #{ou_label(block)}."
  end

  # --- Membresías ---
  defp build_description(%{data: %MembershipStarted{}} = block) do
    "#{person_label(block)} se incorporó como miembro en #{ou_label(block)}."
  end

  defp build_description(%{data: %MembershipPromoted{membership_rank: rank}} = block) do
    "#{person_label(block)} ascendió al rango #{rank} en #{ou_label(block)}."
  end

  defp build_description(%{data: %MembershipDemoted{membership_rank: rank}} = block) do
    "#{person_label(block)} pasó al rango #{rank} en #{ou_label(block)}."
  end

  defp build_description(%{data: %MembershipRevoked{}} = block) do
    "Se revocó la membresía de #{person_label(block)} en #{ou_label(block)}."
  end

  # --- Poderes ---
  defp build_description(%{data: %PowerUpdated{power_id: power_id, power_value: val}} = block) do
    "#{person_label(block)} ajustó «#{power_name(power_id)}» a #{val}% en #{ou_label(block)}."
  end

  defp build_description(%{data: %PowerDelegationActivated{power_id: power_id}} = block) do
    "#{person_label(block)} activó la delegación de «#{power_name(power_id)}» en #{ou_label(block)}."
  end

  defp build_description(%{data: %PowerDelegationDeactivated{power_id: power_id}} = block) do
    "#{person_label(block)} desactivó la delegación de «#{power_name(power_id)}» en #{ou_label(block)}."
  end

  # --- Propuestas y Votaciones ---
  defp build_description(%{data: %ProposalCreated{proposal_title: title}} = block) do
    ou_start = get_ref(block, :ou_start)
    ou_end = block.ou || get_ref(block, :ou_end)
    owner = person_label(block)
    dest = ou_display_name(ou_end, block.ou_id) || "la unidad"

    if ou_start && ou_end && ou_start.ou_id != ou_end.ou_id do
      "#{owner} creó la propuesta «#{truncate(title, 60)}» desde #{ou_start.ou_name} hacia #{dest}."
    else
      "#{owner} creó la propuesta «#{truncate(title, 60)}» en #{dest}."
    end
  end

  defp build_description(%{data: %VoteEmited{vote_value: val}} = block) do
    vote_text =
      case val do
        1 -> "votó a favor"
        0 -> "se abstuvo"
        -1 -> "votó en contra"
        _ -> "emitió su voto"
      end

    "#{person_label(block)} #{vote_text} en «#{proposal_label(block)}»."
  end

  defp build_description(%{data: %ProposalExecuted{}} = block) do
    case block.person do
      %Person{person_name: name} ->
        "#{name} inició la promulgación de «#{proposal_label(block)}»."

      _ ->
        "Se inició la promulgación de «#{proposal_label(block)}»."
    end
  end

  defp build_description(%{data: %ProposalConsumed{proposal_execution_result: result}} = block) do
    case to_string(result) do
      "success" -> "La propuesta «#{proposal_label(block)}» fue promulgada con éxito."
      "failed" -> "La propuesta «#{proposal_label(block)}» falló al promulgarse."
      _ -> "La propuesta «#{proposal_label(block)}» fue consumida."
    end
  end

  # --- Roles ---
  defp build_description(%{data: %OURoleCreated{role_name: name}} = block) do
    "Se creó el rol «#{name}» en #{ou_label(block)}."
  end

  defp build_description(%{data: %OURoleAssigned{}} = block) do
    "Se asignó el rol «#{role_label(block)}» a #{person_label(block)} en #{ou_label(block)}."
  end

  defp build_description(%{data: %OURoleUnassigned{}} = block) do
    "Se quitó el rol «#{role_label(block)}» a #{person_label(block)} en #{ou_label(block)}."
  end

  defp build_description(%{data: %OURoleArchived{}} = block) do
    "Se archivó el rol «#{role_label(block)}» en #{ou_label(block)}."
  end

  # --- Proyectos ---
  defp build_description(%{data: %ProjectCreated{name: name}} = block) do
    "Se creó el proyecto «#{name}» en #{ou_label(block)}."
  end

  defp build_description(%{data: %ProjectUpdated{name: name}} = block) do
    "Se actualizó el proyecto «#{name}» en #{ou_label(block)}."
  end

  defp build_description(%{data: %ProjectArchived{}} = block) do
    "Se archivó el proyecto «#{project_label(block)}» en #{ou_label(block)}."
  end

  defp build_description(%{data: %ProjectTransferred{destination_ou_id: dest_id}} = block) do
    dest =
      case get_ref(block, :destination_ou) do
        %OU{ou_name: name} -> name
        _ -> dest_id || "otra unidad"
      end

    "El proyecto «#{project_label(block)}» fue transferido de #{ou_label(block)} a #{dest}."
  end

  # --- Tareas ---
  defp build_description(%{data: %TaskCreated{name: name}} = block) do
    "Se creó la tarea «#{name}» en el proyecto «#{project_from_ref(block)}»."
  end

  defp build_description(%{data: %TaskUpdated{name: name}} = block) do
    "Se actualizó la tarea «#{name}» en «#{project_from_ref(block)}»."
  end

  defp build_description(%{data: %TaskAssigned{}} = block) do
    "Se asignó la tarea «#{task_label(block)}» a #{person_label(block)} en «#{project_from_ref(block)}»."
  end

  defp build_description(%{data: %TaskCompleted{}} = block) do
    "Se completó la tarea «#{task_label(block)}» en «#{project_from_ref(block)}»."
  end

  defp build_description(%{data: %TaskAbandoned{}} = block) do
    "Se abandonó la tarea «#{task_label(block)}» y volvió al backlog de «#{project_from_ref(block)}»."
  end

  defp build_description(%{data: %TaskCancelled{}} = block) do
    "Se canceló la tarea «#{task_label(block)}» en «#{project_from_ref(block)}»."
  end

  defp build_description(%{data: %TaskEvaluated{score: score}} = block) do
    score_part = if score, do: " con puntaje #{score}", else: ""
    "Se evaluó la tarea «#{task_label(block)}»#{score_part} en «#{project_from_ref(block)}»."
  end

  # --- Recursos y Contabilidad ---
  defp build_description(%{data: %ResourceCreated{name: name, unit_of_measure: unit}} = block) do
    unit_str = if is_binary(unit) and unit != "", do: " (#{unit})", else: ""
    "Se creó el recurso «#{name}»#{unit_str} en #{ou_label(block)}."
  end

  defp build_description(%{data: %ResourceUpdated{name: name}} = block) do
    "Se actualizó el recurso «#{name}» en #{ou_label(block)}."
  end

  defp build_description(%{data: %LedgerCreated{name: name}} = block) do
    ledger_name =
      if is_binary(name) and name != "", do: name, else: ledger_label(block)

    res_part =
      case get_ref(block, :resource) do
        %Resource{name: res_name} -> " (#{res_name})"
        _ -> ""
      end

    "Se aperturó la cuenta «#{ledger_name}»#{res_part} en #{ou_label(block)}."
  end

  defp build_description(%{data: %TransactionRecorded{}} = block) do
    ledgers = get_ref(block, :ledgers) || []
    resources = get_ref(block, :resources) || []

    ledger_part =
      case Enum.map(ledgers, & &1.name) |> Enum.reject(&is_nil/1) |> Enum.uniq() do
        [a, b] -> " entre «#{a}» y «#{b}»"
        [a] -> " en la cuenta «#{a}»"
        many when length(many) > 2 -> " involucrando #{length(many)} cuentas"
        _ -> ""
      end

    res_part =
      case Enum.map(resources, & &1.name) |> Enum.reject(&is_nil/1) |> Enum.uniq() do
        [r | _] -> " (#{r})"
        _ -> ""
      end

    "Transacción contable registrada#{ledger_part}#{res_part}."
  end

  # --- Seguridad y autenticación ---
defp build_description(%{
       data: %UserLoggedIn{
         person_id: person_id,
         browser: browser,
         browser_version: browser_version,
         operating_system: operating_system,
         device_type: device_type
       }
     }) do
  browser_text =
    case {browser, browser_version} do
      {browser, version}
      when is_binary(browser) and browser != "" and
             is_binary(version) and version != "" ->
        "#{browser} #{major_version(version)}"

      {browser, _} when is_binary(browser) and browser != "" ->
          browser

        _  ->
          nil
      end

    context =
      [
        browser_text,
        operating_system,
        device_label(device_type)
      ]
      |> Enum.reject(&empty_value?/1)
      |> Enum.join(" · ")

    if context == "" do
      "#{person_id} inició sesión."
    else
      "#{person_id} inició sesión desde #{context}."
    end
  end

  # --- Fallbacks ---
  defp build_description(%{data: %{__struct__: _} = data}) do
    Map.get(data, :title) || Map.get(data, :name) || "Evento registrado"
  end

  defp build_description(%{data: %{} = data}) do
    data["proposal_title"] || data["ou_name"] || data["name"] || data["title"] ||
      "Evento registrado"
  end

  defp build_description(_), do: "Información no disponible"

  # ===========================================================================
  # 2. Etiquetas legibles en español
  # ===========================================================================

  defp event_label(%{data: %PersonRegistered{}}), do: "Nuevo registro"
  defp event_label(%{data: %UserLoggedIn{}}), do: "Inicio de sesión"
  defp event_label(%{data: %OUCreated{}}), do: "Unidad creada"
  defp event_label(%{data: %OURenamed{}}), do: "Unidad renombrada"
  defp event_label(%{data: %OUGoalUpdated{}}), do: "Objetivo actualizado"
  defp event_label(%{data: %OUAvatarUpdated{}}), do: "Avatar actualizado"
  defp event_label(%{data: %MembershipStarted{}}), do: "Nuevo miembro"
  defp event_label(%{data: %MembershipPromoted{}}), do: "Ascenso"
  defp event_label(%{data: %MembershipDemoted{}}), do: "Cambio de rango"
  defp event_label(%{data: %MembershipRevoked{}}), do: "Membresía revocada"
  defp event_label(%{data: %PowerUpdated{}}), do: "Poder ajustado"
  defp event_label(%{data: %PowerDelegationActivated{}}), do: "Delegación activada"
  defp event_label(%{data: %PowerDelegationDeactivated{}}), do: "Delegación desactivada"
  defp event_label(%{data: %ProposalCreated{}}), do: "Nueva propuesta"
  defp event_label(%{data: %VoteEmited{}}), do: "Voto emitido"
  defp event_label(%{data: %ProposalExecuted{}}), do: "Propuesta ejecutada"
  defp event_label(%{data: %ProposalConsumed{proposal_execution_result: "failed"}}), do: "Error al promulgar"
  defp event_label(%{data: %ProposalConsumed{}}), do: "Propuesta promulgada"
  defp event_label(%{data: %OURoleCreated{}}), do: "Rol creado"
  defp event_label(%{data: %OURoleAssigned{}}), do: "Rol asignado"
  defp event_label(%{data: %OURoleUnassigned{}}), do: "Rol quitado"
  defp event_label(%{data: %OURoleArchived{}}), do: "Rol archivado"
  defp event_label(%{data: %ProjectCreated{}}), do: "Proyecto creado"
  defp event_label(%{data: %ProjectUpdated{}}), do: "Proyecto actualizado"
  defp event_label(%{data: %ProjectArchived{}}), do: "Proyecto archivado"
  defp event_label(%{data: %ProjectTransferred{}}), do: "Proyecto transferido"
  defp event_label(%{data: %TaskCreated{}}), do: "Tarea creada"
  defp event_label(%{data: %TaskUpdated{}}), do: "Tarea actualizada"
  defp event_label(%{data: %TaskAssigned{}}), do: "Tarea asignada"
  defp event_label(%{data: %TaskCompleted{}}), do: "Tarea completada"
  defp event_label(%{data: %TaskAbandoned{}}), do: "Tarea abandonada"
  defp event_label(%{data: %TaskCancelled{}}), do: "Tarea cancelada"
  defp event_label(%{data: %TaskEvaluated{}}), do: "Tarea evaluada"
  defp event_label(%{data: %ResourceCreated{}}), do: "Recurso creado"
  defp event_label(%{data: %ResourceUpdated{}}), do: "Recurso actualizado"
  defp event_label(%{data: %LedgerCreated{}}), do: "Cuenta creada"
  defp event_label(%{data: %TransactionRecorded{}}), do: "Transacción"

  defp event_label(%{event_type: event_type}) when is_binary(event_type) do
    event_type |> String.split(".") |> List.last()
  end

  defp event_label(_), do: "Evento"

  # ===========================================================================
  # 3. Estilo visual (ícono y color por dominio)
  # ===========================================================================

  defp event_style(%UserLoggedIn{}) do
  %{
    icon: "fa-solid fa-right-to-bracket",
    accent: "bg-emerald-400",
    icon_bg: "bg-emerald-50 text-emerald-600"
    }
  end

  defp event_style(%struct{})
       when struct in [ProposalCreated, VoteEmited, ProposalExecuted, ProposalConsumed] do
    %{icon: "fa-solid fa-hand", accent: "bg-purple-400", icon_bg: "bg-purple-50 text-purple-600"}
  end

  defp event_style(%struct{})
       when struct in [OUCreated, OURenamed, OUGoalUpdated, OUAvatarUpdated] do
    %{icon: "fa-solid fa-sitemap", accent: "bg-sky-400", icon_bg: "bg-sky-50 text-sky-600"}
  end

  defp event_style(%struct{})
       when struct in [
              PersonRegistered,
              MembershipStarted,
              MembershipPromoted,
              MembershipDemoted,
              MembershipRevoked
            ] do
    %{
      icon: "fa-solid fa-users-between-lines",
      accent: "bg-blue-400",
      icon_bg: "bg-blue-50 text-blue-600"
    }
  end

  defp event_style(%struct{})
       when struct in [OURoleCreated, OURoleAssigned, OURoleUnassigned, OURoleArchived] do
    %{
      icon: "fa-solid fa-id-card-clip",
      accent: "bg-indigo-400",
      icon_bg: "bg-indigo-50 text-indigo-600"
    }
  end

  defp event_style(%struct{})
       when struct in [PowerUpdated, PowerDelegationActivated, PowerDelegationDeactivated] do
    %{icon: "fa-solid fa-bolt", accent: "bg-amber-400", icon_bg: "bg-amber-50 text-amber-600"}
  end

  defp event_style(%struct{})
       when struct in [
              ProjectCreated,
              ProjectUpdated,
              ProjectArchived,
              ProjectTransferred,
              TaskCreated,
              TaskUpdated,
              TaskAssigned,
              TaskCompleted,
              TaskAbandoned,
              TaskCancelled,
              TaskEvaluated
            ] do
    %{
      icon: "fa-solid fa-briefcase",
      accent: "bg-aurora_orange",
      icon_bg: "bg-orange-50 text-aurora_orange"
    }
  end

  defp event_style(%struct{})
       when struct in [ResourceCreated, ResourceUpdated, LedgerCreated, TransactionRecorded] do
    %{
      icon: "fa-solid fa-piggy-bank",
      accent: "bg-emerald-400",
      icon_bg: "bg-emerald-50 text-emerald-600"
    }
  end

  defp event_style(_) do
    %{icon: "fa-solid fa-circle-dot", accent: "bg-gray-300", icon_bg: "bg-gray-100 text-gray-500"}
  end

  # ===========================================================================
  # 4. Enlaces navegables y trazabilidad a propuesta
  # ===========================================================================

  defp build_link(%{entity_type: "proposal", entity_id: id}, ctx_ou) when is_binary(id),
    do: with_context("/app/proposals/#{URI.encode_www_form(id)}", ctx_ou)

  defp build_link(%{entity_type: "project", entity_id: id}, ctx_ou) when is_binary(id),
    do: with_context("/app/projects/#{URI.encode_www_form(id)}", ctx_ou)

  defp build_link(%{entity_type: "task", entity_id: id}, ctx_ou) when is_binary(id),
    do: with_context("/app/tasks/#{URI.encode_www_form(id)}", ctx_ou)

  defp build_link(%{entity_type: "ledger", entity_id: id}, ctx_ou) when is_binary(id),
    do: with_context("/app/ledger/#{URI.encode_www_form(id)}", ctx_ou)

  defp build_link(%{entity_type: "person", entity_id: id}, ctx_ou) when is_binary(id),
    do: with_context("/app/members/#{URI.encode_www_form(id)}", ctx_ou)

  defp build_link(%{entity_type: "membership", person_id: id}, ctx_ou) when is_binary(id),
    do: with_context("/app/members/#{URI.encode_www_form(id)}", ctx_ou)

  defp build_link(%{entity_type: "role", ou_id: ou_id}, _ctx_ou) when is_binary(ou_id),
    do: with_context("/app/roles", ou_id)

  defp build_link(%{entity_type: "resource", ou_id: ou_id}, _ctx_ou) when is_binary(ou_id),
    do: with_context("/app/resources", ou_id)

  defp build_link(%{entity_type: "ou", entity_id: id}, _ctx_ou) when is_binary(id),
    do: with_context("/app/home", id)

  defp build_link(%{entity_type: "transaction"} = block, ctx_ou) do
    case get_ref(block, :ledgers) do
      [%Ledger{ledger_id: id} | _] ->
        with_context("/app/ledger/#{URI.encode_www_form(id)}", ctx_ou)

      _ ->
        nil
    end
  end

  defp build_link(_, _), do: nil

  defp build_proposal_ref(%{entity_type: "proposal"}, _ctx_ou), do: nil

  defp build_proposal_ref(block, ctx_ou) do
    case get_ref(block, :proposal) do
      %Proposal{proposal_id: id, proposal_title: title} ->
        %{
          id: id,
          title: truncate(title, 45),
          link: with_context("/app/proposals/#{URI.encode_www_form(id)}", ctx_ou)
        }

      _ ->
        case Map.get(block.refs || %{}, "proposal_id") do
          id when is_binary(id) and id != "" ->
            %{
              id: id,
              title: id,
              link: with_context("/app/proposals/#{URI.encode_www_form(id)}", ctx_ou)
            }

          _ ->
            nil
        end
    end
  end

  defp with_context(path, nil), do: path
  defp with_context(path, ""), do: path
  defp with_context(path, ou_id), do: "#{path}?context=#{URI.encode_www_form(ou_id)}"

  # ===========================================================================
  # 5. Helpers de resolución de nombres
  # ===========================================================================

  defp get_ref(%{hydrated_refs: %{} = refs}, key), do: Map.get(refs, key)
  defp get_ref(_, _), do: nil

  defp person_label(%{person: %Person{person_name: name}}) when is_binary(name) and name != "",
    do: name

  defp person_label(%{person_id: id}) when is_binary(id) and id != "", do: id
  defp person_label(_), do: "Un participante"

  defp ou_display_name(%OU{ou_name: name}, _) when is_binary(name) and name != "", do: name
  defp ou_display_name(_, id) when is_binary(id) and id != "", do: id
  defp ou_display_name(_, _), do: nil

  defp ou_label(block), do: ou_display_name(block.ou, block.ou_id) || "la unidad"

  defp proposal_label(%{entity: %Proposal{proposal_title: title}})
       when is_binary(title) and title != "" do
    truncate(title, 50)
  end

  defp proposal_label(%{data: %{proposal_id: id}}) when is_binary(id), do: id
  defp proposal_label(%{entity_id: id}) when is_binary(id), do: id
  defp proposal_label(_), do: "la propuesta"

  defp role_label(%{entity: %OURole{role_name: name}}) when is_binary(name) and name != "",
    do: name

  defp role_label(%{entity_id: id}) when is_binary(id), do: id
  defp role_label(_), do: "el rol"

  defp project_label(%{entity: %Project{name: name}}) when is_binary(name) and name != "",
    do: name

  defp project_label(%{entity_id: id}) when is_binary(id), do: id
  defp project_label(_), do: "el proyecto"

  defp project_from_ref(block) do
    case get_ref(block, :project) do
      %Project{name: name} when is_binary(name) and name != "" -> name
      _ -> Map.get(block.refs || %{}, "project_id") || "el proyecto"
    end
  end

  defp task_label(%{entity: %Task{name: name}}) when is_binary(name) and name != "", do: name
  defp task_label(%{entity_id: id}) when is_binary(id), do: id
  defp task_label(_), do: "la tarea"

  defp ledger_label(%{entity: %Ledger{name: name}}) when is_binary(name) and name != "", do: name
  defp ledger_label(%{entity_id: id}) when is_binary(id), do: id
  defp ledger_label(_), do: "la cuenta"

  defp power_name(power_id) when is_binary(power_id) do
    case GovPowerContext.get_gov_power(power_id) do
      {:ok, %{name: name}} when is_binary(name) and name != "" -> name
      _ -> power_id
    end
  end

  defp power_name(_), do: "poder"

  defp device_label("desktop"), do: "Escritorio"
  defp device_label("mobile"), do: "Móvil"
  defp device_label("tablet"), do: "Tablet"
  defp device_label(nil), do: nil
  defp device_label(value), do: value

  defp major_version(version) when is_binary(version) do
    version
    |> String.split(".")
    |> List.first()
  end

  defp major_version(_), do: nil

  defp empty_value?(nil), do: true
  defp empty_value?(""), do: true
  defp empty_value?(_), do: false

  defp truncate(nil, _len), do: ""

  defp truncate(text, len) when is_binary(text) do
    if String.length(text) > len, do: String.slice(text, 0, len) <> "...", else: text
  end
end
