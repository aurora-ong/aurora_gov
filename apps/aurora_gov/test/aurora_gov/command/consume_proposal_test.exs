defmodule AuroraGov.Command.ConsumeProposalTest do
  use AuroraGov.CommandCase, async: false

  alias AuroraGov.Command.{
    RegisterPerson,
    CreateOU,
    StartMembership,
    PromoteMembership,
    CreateProposal,
    ExecuteProposal,
    ConsumeProposal
  }

  alias AuroraGov.Event.ProposalConsumed
  alias AuroraGov.Aggregate.Proposal

  describe "ConsumeProposal command" do
    setup do
      # Prepara una propuesta activa (prop_consume) lista para probar su transición :executing -> :consumed.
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
                 ou_goal: "Probar consumo de propuestas"
               })

      assert :ok = dispatch_command(%StartMembership{ou_id: "root_ou", person_id: "person_alice"})
      assert :ok = dispatch_command(%PromoteMembership{ou_id: "root_ou", person_id: "person_alice"})

      assert :ok =
               dispatch_command(%CreateProposal{
                 proposal_id: "prop_consume",
                 proposal_title: "Propuesta consumible",
                 proposal_description: "Propuesta para validar el consumo posterior a ejecución",
                 proposal_ou_origin: "root_ou",
                 proposal_ou_end: "root_ou",
                 proposal_person_id: "person_alice",
                 proposal_power_id: "org.ou.rename",
                 proposal_power_data: %{"ou_id" => "root_ou", "ou_name" => "Consumida"},
                 proposal_use_delegated: false
               })

      :ok
    end

    test "consume exitosamente una propuesta en estado :executing" do
      # Primero se ejecuta la propuesta y luego se registra el resultado de consumo.
      assert :ok = dispatch_command(%ExecuteProposal{proposal_id: "prop_consume"})

      command = %ConsumeProposal{
        proposal_id: "prop_consume",
        proposal_execution_result: "success",
        proposal_execution_error: nil
      }

      assert :ok = dispatch_command(command)

      assert_receive_event(AuroraGov, ProposalConsumed, fn event ->
        assert event.proposal_id == "prop_consume"
        assert event.proposal_execution_result == "success"
        assert event.proposal_execution_error == nil
      end)

      assert %Proposal{
               proposal_id: "prop_consume",
               proposal_status: :consumed
             } = AuroraGov.aggregate_state(Proposal, "prop_consume")
    end

    test "falla al consumir si la propuesta sigue en estado :active o no existe" do
      # No se puede consumir una propuesta que aún no ha pasado por :executing.
      assert {:error, :proposal_invalid_status} =
               dispatch_command(%ConsumeProposal{
                 proposal_id: "prop_consume",
                 proposal_execution_result: "success"
               })

      assert {:error, :proposal_invalid_status} =
               dispatch_command(%ConsumeProposal{
                 proposal_id: "prop_inexistente",
                 proposal_execution_result: "failed",
                 proposal_execution_error: "not_found"
               })
    end

    test "falla al intentar consumir dos veces la misma propuesta" do
      # Una vez consumida, la propuesta no puede volver a consumirse.
      assert :ok = dispatch_command(%ExecuteProposal{proposal_id: "prop_consume"})

      assert :ok =
               dispatch_command(%ConsumeProposal{
                 proposal_id: "prop_consume",
                 proposal_execution_result: "success"
               })

      assert {:error, :proposal_invalid_status} =
               dispatch_command(%ConsumeProposal{
                 proposal_id: "prop_consume",
                 proposal_execution_result: "success"
               })
    end
  end
end
