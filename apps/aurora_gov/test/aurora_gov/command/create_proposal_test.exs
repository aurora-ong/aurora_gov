defmodule AuroraGov.Command.CreateProposalTest do
  use AuroraGov.CommandCase, async: false

  alias AuroraGov.Command.{
    RegisterPerson,
    CreateOU,
    StartMembership,
    PromoteMembership,
    UpdatePower,
    ActivatePowerDelegation,
    CreateProposal
  }

  alias AuroraGov.Event.{ProposalCreated, VoteEmited}
  alias AuroraGov.Aggregate.Proposal

  describe "CreateProposal command" do
    setup do
      # Prepara jerarquía root_ou -> root_ou.child_ou, con Alice (regular en ambas) y Bob (junior en root_ou).
      assert :ok =
               dispatch_command(%RegisterPerson{
                 person_id: "person_alice",
                 person_name: "Alice",
                 person_mail: "alice@example.com",
                 person_password: "password123"
               })

      assert :ok =
               dispatch_command(%RegisterPerson{
                 person_id: "person_bob",
                 person_name: "Bob",
                 person_mail: "bob@example.com",
                 person_password: "password123"
               })

      assert :ok =
               dispatch_command(%CreateOU{
                 ou_id: "root_ou",
                 ou_name: "Root OU",
                 ou_description: "OU raíz",
                 ou_goal: "Objetivo raíz"
               })

      assert :ok =
               dispatch_command(%CreateOU{
                 ou_id: "root_ou.child_ou",
                 ou_name: "Child OU",
                 ou_description: "OU hija",
                 ou_goal: "Objetivo hija"
               })

      assert :ok = dispatch_command(%StartMembership{ou_id: "root_ou", person_id: "person_alice"})
      assert :ok = dispatch_command(%PromoteMembership{ou_id: "root_ou", person_id: "person_alice"})
      assert :ok = dispatch_command(%StartMembership{ou_id: "root_ou.child_ou", person_id: "person_alice"})
      assert :ok = dispatch_command(%PromoteMembership{ou_id: "root_ou.child_ou", person_id: "person_alice"})

      assert :ok = dispatch_command(%StartMembership{ou_id: "root_ou", person_id: "person_bob"})

      assert :ok =
               dispatch_command(%UpdatePower{
                 person_id: "person_alice",
                 ou_id: "root_ou",
                 power_id: "org.ou.rename",
                 power_value: 60
               })

      :ok
    end

    test "crea exitosamente una propuesta calculando votantes y sensibilidad del árbol" do
      # Alice (regular) crea una propuesta dirigida a root_ou.child_ou sin delegación.
      command = %CreateProposal{
        proposal_id: "prop_1",
        proposal_title: "Renombrar unidad hija",
        proposal_description: "Propuesta para actualizar el nombre de la unidad hija",
        proposal_ou_origin: "root_ou.child_ou",
        proposal_ou_end: "root_ou.child_ou",
        proposal_person_id: "person_alice",
        proposal_power_id: "org.ou.rename",
        proposal_power_data: %{"ou_id" => "root_ou.child_ou", "ou_name" => "Nuevo Nombre"},
        proposal_use_delegated: false
      }

      assert :ok = dispatch_command(command)

      assert_receive_event(AuroraGov, ProposalCreated, fn event ->
        assert event.proposal_id == "prop_1"
        assert event.proposal_owner_id == "person_alice"
        assert event.proposal_power_sensibility == %{root_ou: 60.0, "root_ou.child_ou": 0}
        assert Map.has_key?(event.proposal_voters, :person_alice)
        refute Map.has_key?(event.proposal_voters, :person_bob)
      end)

      assert %Proposal{
               proposal_id: "prop_1",
               proposal_status: :active,
               proposal_votes: %{"person_alice" => %Proposal.Vote{vote_value: nil}}
             } = AuroraGov.aggregate_state(Proposal, "prop_1")
    end

    test "emite votos delegados automáticamente cuando proposal_use_delegated es true" do
      # Registramos a Carol como regular en root_ou (sin membresía en child_ou) y activamos su delegación en child_ou.
      assert :ok =
               dispatch_command(%RegisterPerson{
                 person_id: "person_carol",
                 person_name: "Carol",
                 person_mail: "carol@example.com",
                 person_password: "password123"
               })

      assert :ok = dispatch_command(%StartMembership{ou_id: "root_ou", person_id: "person_carol"})
      assert :ok = dispatch_command(%PromoteMembership{ou_id: "root_ou", person_id: "person_carol"})

      assert :ok =
               dispatch_command(%ActivatePowerDelegation{
                 person_id: "person_carol",
                 ou_id: "root_ou.child_ou",
                 power_id: "org.ou.rename"
               })

      command = %CreateProposal{
        proposal_id: "prop_delegated",
        proposal_title: "Propuesta con delegación",
        proposal_description: "Propuesta que aprovecha la delegación dinámica",
        proposal_ou_origin: "root_ou.child_ou",
        proposal_ou_end: "root_ou.child_ou",
        proposal_person_id: "person_alice",
        proposal_power_id: "org.ou.rename",
        proposal_power_data: %{"ou_id" => "root_ou.child_ou", "ou_name" => "Con Delegación"},
        proposal_use_delegated: true
      }

      assert :ok = dispatch_command(command)

      assert_receive_event(
        AuroraGov,
        VoteEmited,
        fn event -> event.proposal_id == "prop_delegated" and event.person_id == "person_carol" end,
        fn event ->
          assert event.vote_value == 1
          assert event.vote_type == "delegated"
        end
      )
    end

    test "falla si la persona tiene rango junior en la OU de origen" do
      # Bob es junior en root_ou, por lo que no puede iniciar propuestas.
      command = %CreateProposal{
        proposal_id: "prop_junior",
        proposal_title: "Propuesta inválida",
        proposal_description: "Intento de creación con rango insuficiente",
        proposal_ou_origin: "root_ou",
        proposal_ou_end: "root_ou",
        proposal_person_id: "person_bob",
        proposal_power_id: "org.ou.rename",
        proposal_power_data: %{},
        proposal_use_delegated: false
      }

      assert {:error, :insufficient_rank} = dispatch_command(command)
    end

    test "falla si la OU de origen no existe o la persona no es miembro" do
      # Verifica error por OU origen inexistente.
      assert {:error, :ou_not_exists} =
               dispatch_command(%CreateProposal{
                 proposal_id: "prop_no_ou",
                 proposal_title: "Sin OU",
                 proposal_description: "Propuesta con OU origen inexistente",
                 proposal_ou_origin: "no_existe",
                 proposal_ou_end: "root_ou",
                 proposal_person_id: "person_alice",
                 proposal_power_id: "org.ou.rename",
                 proposal_power_data: %{},
                 proposal_use_delegated: false
               })

      # Verifica error cuando la persona no está registrada.
      assert {:error, :person_not_exists} =
               dispatch_command(%CreateProposal{
                 proposal_id: "prop_no_person",
                 proposal_title: "Sin Persona",
                 proposal_description: "Propuesta con persona no registrada",
                 proposal_ou_origin: "root_ou",
                 proposal_ou_end: "root_ou",
                 proposal_person_id: "fantasma",
                 proposal_power_id: "org.ou.rename",
                 proposal_power_data: %{},
                 proposal_use_delegated: false
               })
    end

    test "falla si ya existe una propuesta con el mismo ID" do
      command = %CreateProposal{
        proposal_id: "prop_dup",
        proposal_title: "Propuesta original",
        proposal_description: "Primera propuesta con este identificador",
        proposal_ou_origin: "root_ou",
        proposal_ou_end: "root_ou",
        proposal_person_id: "person_alice",
        proposal_power_id: "org.ou.rename",
        proposal_power_data: %{},
        proposal_use_delegated: false
      }

      assert :ok = dispatch_command(command)
      assert {:error, :proposal_already_exists} = dispatch_command(command)
    end
  end
end
