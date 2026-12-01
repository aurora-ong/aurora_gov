defmodule AuroraGov.Test.Command.AgreementTest do
  use AuroraGov.Test.CommandCase, async: false

  alias AuroraGov.Command.{
    RegisterPerson,
    CreateOU,
    StartMembership,
    PromoteMembership,
    EnactAgreement,
    UpdateAgreement,
    RepealAgreement
  }

  alias AuroraGov.Event.{AgreementEnacted, AgreementUpdated, AgreementRepealed}
  alias AuroraGov.Aggregate.OU
  alias AuroraGov.Context.{AgreementContext, ProposalContext}
  alias AuroraGov.Projector.Model.{Agreement, Proposal}

  defp dispatch_strong(command) do
    AuroraGov.dispatch(command, consistency: :strong)
  end

  defp wait_until(fun, attempts \\ 40)
  defp wait_until(fun, 0), do: fun.()

  defp wait_until(fun, attempts) do
    if fun.() do
      true
    else
      Process.sleep(25)
      wait_until(fun, attempts - 1)
    end
  end

  describe "validaciones de cambioset" do
    test "EnactAgreement genera agreement_id y acepta valid_until opcional" do
      cs =
        EnactAgreement.new(
          %{
            "title" => "Política de transparencia",
            "valid_from" => "2026-01-01",
            "valid_until" => "",
            "body" => "Todas las decisiones estratégicas deben documentarse."
          },
          context: %{end_ou_id: "root"}
        )

      assert cs.valid?
      assert Ecto.Changeset.get_field(cs, :ou_id) == "root"
      assert is_binary(Ecto.Changeset.get_field(cs, :agreement_id))
      assert Ecto.Changeset.get_field(cs, :valid_until) == nil
    end

    test "rechaza rango de fechas invertido (valid_until < valid_from)" do
      cs =
        EnactAgreement.new(
          %{
            "title" => "Acuerdo con fechas inválidas",
            "valid_from" => "2026-06-10",
            "valid_until" => "2026-06-01",
            "body" => "Texto suficientemente largo para pasar validación."
          },
          context: %{end_ou_id: "root"}
        )

      refute cs.valid?
      assert {:valid_until, _} = hd(cs.errors)
    end
  end

  describe "ciclo de vida, herencia jerárquica e historial de Acuerdos" do
    setup do
      assert :ok =
               dispatch_strong(%RegisterPerson{
                 person_id: "alice",
                 person_name: "Alice Governance",
                 person_mail: "alice@example.com",
                 person_password: "secret_password_123"
               })

      assert :ok =
               dispatch_strong(%CreateOU{
                 ou_id: "root",
                 ou_name: "Unidad Raíz",
                 ou_description: "Raíz",
                 ou_goal: "Coordinar"
               })

      assert :ok =
               dispatch_strong(%CreateOU{
                 ou_id: "root.area",
                 ou_name: "Área Operativa",
                 ou_description: "Área",
                 ou_goal: "Operar"
               })

      assert :ok =
               dispatch_strong(%CreateOU{
                 ou_id: "root.area.team",
                 ou_name: "Equipo Alfa",
                 ou_description: "Equipo",
                 ou_goal: "Ejecutar"
               })

      assert :ok = dispatch_strong(%StartMembership{ou_id: "root", person_id: "alice"})
      assert :ok = dispatch_strong(%PromoteMembership{ou_id: "root", person_id: "alice"})
      :ok
    end

    test "promulga, edita y deroga un acuerdo actualizando agregado, proyección e historial" do
      today = Date.utc_today()
      valid_from = Date.add(today, -5)
      valid_until = Date.add(today, 10)

      assert :ok =
               dispatch_strong(%EnactAgreement{
                 ou_id: "root",
                 agreement_id: "agr_1",
                 title: "Acuerdo de Convivencia",
                 valid_from: valid_from,
                 valid_until: valid_until,
                 body: "Respeto mutuo y comunicación abierta en todos los espacios."
               })

      assert_receive_event(AuroraGov, AgreementEnacted, fn event ->
        assert event.agreement_id == "agr_1"
        assert event.version == 1
      end)

      agreement = AgreementContext.get_agreement("agr_1")
      assert agreement.title == "Acuerdo de Convivencia"
      assert agreement.version == 1
      assert agreement.status == :active
      assert Agreement.effective_status(agreement, today) == :active
      assert Agreement.days_until_expiration(agreement, today) == 10

      # Editar acuerdo incrementa versión y actualiza texto/fechas
      assert :ok =
               dispatch_strong(%UpdateAgreement{
                 ou_id: "root",
                 agreement_id: "agr_1",
                 title: "Acuerdo de Convivencia Actualizado",
                 valid_from: valid_from,
                 valid_until: nil,
                 body: "Versión ampliada con vigencia indefinida para toda la organización."
               })

      assert_receive_event(AuroraGov, AgreementUpdated, fn event ->
        assert event.agreement_id == "agr_1"
        assert event.version == 2
      end)

      updated = AgreementContext.get_agreement("agr_1")
      assert updated.title == "Acuerdo de Convivencia Actualizado"
      assert updated.version == 2
      assert updated.valid_until == nil
      assert Agreement.effective_status(updated, today) == :active

      # Derogar acuerdo
      assert :ok =
               dispatch_strong(%RepealAgreement{
                 ou_id: "root",
                 agreement_id: "agr_1"
               })

      assert_receive_event(AuroraGov, AgreementRepealed, fn event ->
        assert event.agreement_id == "agr_1"
      end)

      repealed = AgreementContext.get_agreement("agr_1")
      assert repealed.status == :repealed
      assert repealed.repealed_at != nil
      assert Agreement.effective_status(repealed, today) == :repealed

      # No permite editar ni volver a derogar un acuerdo derogado
      assert {:error, :agreement_repealed} =
               dispatch_strong(%UpdateAgreement{
                 ou_id: "root",
                 agreement_id: "agr_1",
                 title: "Intento inválido",
                 valid_from: valid_from,
                 valid_until: nil,
                 body: "No debería permitirse editar un acuerdo derogado."
               })

      assert {:error, :agreement_already_repealed} =
               dispatch_strong(%RepealAgreement{ou_id: "root", agreement_id: "agr_1"})

      # Historial desde gov_blockchain contiene los 3 eventos hidratados
      history = AgreementContext.list_agreement_history("agr_1")
      assert length(history) == 3
      assert Enum.all?(history, &match?(%Agreement{agreement_id: "agr_1"}, &1.entity))

      # Estado en el agregado OU
      assert %OU{ou_agreements: %{"agr_1" => %{status: :repealed, version: 2}}} =
               AuroraGov.aggregate_state(OU, "root")
    end

    test "los acuerdos heredan automáticamente hacia todas las subunidades y respetan estados temporales" do
      today = Date.utc_today()

      # Acuerdo vigente en root (heredado por root.area y root.area.team)
      assert :ok =
               dispatch_strong(%EnactAgreement{
                 ou_id: "root",
                 agreement_id: "agr_root_active",
                 title: "Estatuto General",
                 valid_from: Date.add(today, -30),
                 valid_until: nil,
                 body: "Normas generales aplicables a toda la organización."
               })

      # Acuerdo programado en root.area
      assert :ok =
               dispatch_strong(%EnactAgreement{
                 ou_id: "root.area",
                 agreement_id: "agr_area_future",
                 title: "Protocolo Futuro",
                 valid_from: Date.add(today, 15),
                 valid_until: Date.add(today, 90),
                 body: "Entrará en vigencia el próximo mes."
               })

      # Acuerdo vencido en root.area.team
      assert :ok =
               dispatch_strong(%EnactAgreement{
                 ou_id: "root.area.team",
                 agreement_id: "agr_team_expired",
                 title: "Campaña Pasada",
                 valid_from: Date.add(today, -60),
                 valid_until: Date.add(today, -10),
                 body: "Acuerdo temporal que ya finalizó."
               })

      team_agreements = AgreementContext.list_agreements_for_ou("root.area.team")
      team_ids = Enum.map(team_agreements, & &1.agreement_id)

      assert "agr_root_active" in team_ids
      assert "agr_area_future" in team_ids
      assert "agr_team_expired" in team_ids

      # Root solo ve sus propios acuerdos, no los de subunidades
      root_ids = AgreementContext.list_agreements_for_ou("root") |> Enum.map(& &1.agreement_id)
      assert root_ids == ["agr_root_active"]

      # list_own_agreements solo devuelve los de la OU exacta
      assert Enum.map(AgreementContext.list_own_agreements("root.area"), & &1.agreement_id) == [
               "agr_area_future"
             ]

      # Estados efectivos y contador de vigentes (solo agr_root_active está vigente hoy)
      assert Agreement.effective_status(AgreementContext.get_agreement("agr_area_future"), today) ==
               :scheduled

      assert Agreement.effective_status(AgreementContext.get_agreement("agr_team_expired"), today) ==
               :expired

      assert AgreementContext.count_active_agreements_by_ou("root.area.team", today) == 1
    end

    test "promulgación mediante propuesta de gobernanza vincula la propuesta en el historial del acuerdo" do
      today = Date.utc_today()

      {:ok, proposal_state} =
        ProposalContext.create_proposal!(%{
          "proposal_title" => "Promulgar política de horarios",
          "proposal_description" => "Establece horarios flexibles para todas las subunidades",
          "proposal_ou_origin" => "root",
          "proposal_ou_end" => "root",
          "proposal_person_id" => "alice",
          "proposal_power_id" => "org.agreement.enact",
          "proposal_power_data" => %{
            "ou_id" => "root",
            "agreement_id" => "agr_via_prop",
            "title" => "Política de Horarios Flexibles",
            "valid_from" => Date.to_iso8601(today),
            "valid_until" => "",
            "body" => "Cada equipo organiza sus horarios respetando las metas semanales."
          }
        })

      proposal_id = proposal_state.proposal_id

      {:ok, _} =
        ProposalContext.apply_proposal_vote!(%{
          "proposal_id" => proposal_id,
          "person_id" => "alice",
          "vote_value" => 1,
          "vote_comment" => "Aprobado",
          "vote_type" => "direct"
        })

      {:ok, _} = ProposalContext.consume_proposal!(proposal_id, "alice")

      assert wait_until(fn ->
               AgreementContext.get_agreement("agr_via_prop") != nil and
                 length(AgreementContext.list_agreement_history("agr_via_prop")) == 1
             end)

      agreement = AgreementContext.get_agreement("agr_via_prop")
      assert agreement.title == "Política de Horarios Flexibles"
      assert agreement.valid_until == nil

      [block] = AgreementContext.list_agreement_history("agr_via_prop")
      assert block.refs["proposal_id"] == proposal_id
      assert %Proposal{proposal_title: "Promulgar política de horarios"} =
               block.hydrated_refs[:proposal]
    end
  end
end
