defmodule AuroraGov.Command.ApplyProposalVoteTest do
  use AuroraGov.CommandCase, async: false

  alias AuroraGov.Command.{
    RegisterPerson,
    CreateOU,
    StartMembership,
    PromoteMembership,
    CreateProposal,
    ApplyProposalVote,
    ExecuteProposal
  }

  alias AuroraGov.Event.VoteEmited
  alias AuroraGov.Aggregate.Proposal

  describe "ApplyProposalVote command" do
    setup do
      # Crea una propuesta activa en root_ou con Alice como votante elegible.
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
                 ou_goal: "Probar votación"
               })

      assert :ok = dispatch_command(%StartMembership{ou_id: "root_ou", person_id: "person_alice"})
      assert :ok = dispatch_command(%PromoteMembership{ou_id: "root_ou", person_id: "person_alice"})

      assert :ok =
               dispatch_command(%CreateProposal{
                 proposal_id: "prop_vote",
                 proposal_title: "Propuesta votable",
                 proposal_description: "Propuesta activa para probar emisión de votos",
                 proposal_ou_origin: "root_ou",
                 proposal_ou_end: "root_ou",
                 proposal_person_id: "person_alice",
                 proposal_power_id: "org.ou.rename",
                 proposal_power_data: %{"ou_id" => "root_ou", "ou_name" => "Renombrada"},
                 proposal_use_delegated: false
               })

      :ok
    end

    test "emite exitosamente un voto en una propuesta activa" do
      # Alice vota a favor (+1) y se actualiza su entrada en proposal_votes.
      command = %ApplyProposalVote{
        proposal_id: "prop_vote",
        person_id: "person_alice",
        vote_value: 1,
        vote_comment: "De acuerdo con el cambio",
        vote_type: "direct"
      }

      assert :ok = dispatch_command(command)

      assert_receive_event(AuroraGov, VoteEmited, fn event ->
        assert event.proposal_id == "prop_vote"
        assert event.person_id == "person_alice"
        assert event.vote_value == 1
        assert event.vote_comment == "De acuerdo con el cambio"
        assert event.vote_type == "direct"
        assert is_binary(event.vote_id)
      end)

      assert %Proposal{
               proposal_votes: %{
                 "person_alice" => %Proposal.Vote{vote_value: 1}
               }
             } = AuroraGov.aggregate_state(Proposal, "prop_vote")
    end

    test "rechaza votos cuando la propuesta no existe o no está activa" do
      # Nota: en el handler actual, la cláusula general para %Proposal{} captura propuestas sin estado :active
      # retornando {:error, :unexpected_error}.
      nonexistent_vote = %ApplyProposalVote{
        proposal_id: "prop_inexistente",
        person_id: "person_alice",
        vote_value: 1,
        vote_comment: "No debería pasar",
        vote_type: "direct"
      }

      assert {:error, :unexpected_error} = dispatch_command(nonexistent_vote)

      # Ejecutamos prop_vote (sensibilidad inicial es 0%, así que pasa directo a :executing)
      assert :ok = dispatch_command(%ExecuteProposal{proposal_id: "prop_vote"})

      assert {:error, :unexpected_error} =
               dispatch_command(%ApplyProposalVote{
                 proposal_id: "prop_vote",
                 person_id: "person_alice",
                 vote_value: -1,
                 vote_comment: "Voto tardío",
                 vote_type: "direct"
               })
    end
  end
end
