defmodule AuroraGov.Command.ExecuteProposalTest do
  use AuroraGov.CommandCase, async: false

  alias AuroraGov.Command.{
    RegisterPerson,
    CreateOU,
    StartMembership,
    PromoteMembership,
    UpdatePower,
    CreateProposal,
    ApplyProposalVote,
    ExecuteProposal
  }

  alias AuroraGov.Event.ProposalExecuted
  alias AuroraGov.Aggregate.Proposal

  describe "ExecuteProposal command" do
    setup do
      # Configura una OU con sensibilidad 100% en org.ou.rename para requerir voto positivo explícito.
      assert :ok =
               dispatch_command(%RegisterPerson{
                 person_id: "person_alice",
                 person_name: "Alice",
                 person_mail: "alice@example.com",
                 person_password: "password123"
               })

      assert :ok =
               dispatch_command(%CreateOU{
                 ou_id: "root_ou",
                 ou_name: "Root OU",
                 ou_description: "OU raíz",
                 ou_goal: "Probar ejecución de propuestas"
               })

      assert :ok = dispatch_command(%StartMembership{ou_id: "root_ou", person_id: "person_alice"})
      assert :ok = dispatch_command(%PromoteMembership{ou_id: "root_ou", person_id: "person_alice"})

      assert :ok =
               dispatch_command(%UpdatePower{
                 person_id: "person_alice",
                 ou_id: "root_ou",
                 power_id: "org.ou.rename",
                 power_value: 100
               })

      assert :ok =
               dispatch_command(%CreateProposal{
                 proposal_id: "prop_exec",
                 proposal_title: "Propuesta ejecutable",
                 proposal_description: "Requiere 100% de aprobación para ejecutarse",
                 proposal_ou_origin: "root_ou",
                 proposal_ou_end: "root_ou",
                 proposal_person_id: "person_alice",
                 proposal_power_id: "org.ou.rename",
                 proposal_power_data: %{"ou_id" => "root_ou", "ou_name" => "Ejecutada"},
                 proposal_use_delegated: false
               })

      :ok
    end

    test "falla al ejecutar si el score requerido aún no se alcanza" do
      # Sin votos emitidos, current_score (0) < required_score (1), por lo que falla con :score_not_met.
      assert {:error, :score_not_met} = dispatch_command(%ExecuteProposal{proposal_id: "prop_exec"})
    end

    test "ejecuta exitosamente una propuesta activa cuando alcanza el score" do
      # Con el voto positivo de Alice se alcanza el 100% requerido y pasa a estado :executing.
      assert :ok =
               dispatch_command(%ApplyProposalVote{
                 proposal_id: "prop_exec",
                 person_id: "person_alice",
                 vote_value: 1,
                 vote_comment: "Aprobado",
                 vote_type: "direct"
               })

      assert :ok = dispatch_command(%ExecuteProposal{proposal_id: "prop_exec"})

      assert_receive_event(AuroraGov, ProposalExecuted, fn event ->
        assert event.proposal_id == "prop_exec"
        assert event.proposal_power_id == "org.ou.rename"
        assert event.proposal_power_data == %{ou_id: "root_ou", ou_name: "Ejecutada"}
      end)

      assert %Proposal{
               proposal_id: "prop_exec",
               proposal_status: :executing
             } = AuroraGov.aggregate_state(Proposal, "prop_exec")
    end

    test "falla si la propuesta no existe o ya no está en estado activo" do
      # Una propuesta inexistente tiene status nil -> :proposal_invalid_status.
      assert {:error, :proposal_invalid_status} =
               dispatch_command(%ExecuteProposal{proposal_id: "prop_inexistente"})

      # Tras ejecutar una vez, un segundo ExecuteProposal también falla con :proposal_invalid_status.
      assert :ok =
               dispatch_command(%ApplyProposalVote{
                 proposal_id: "prop_exec",
                 person_id: "person_alice",
                 vote_value: 1,
                 vote_comment: "Aprobado",
                 vote_type: "direct"
               })

      assert :ok = dispatch_command(%ExecuteProposal{proposal_id: "prop_exec"})

      assert {:error, :proposal_invalid_status} =
               dispatch_command(%ExecuteProposal{proposal_id: "prop_exec"})
    end
  end
end
