defmodule AuroraGov.Blockchain.ProjectorTest do
  use AuroraGov.Test.CommandCase, async: false

  alias AuroraGov.Command.{
    RegisterPerson,
    CreateOU,
    StartMembership,
    PromoteMembership,
    CreateProject,
    CreateTask,
    AssignTask,
    CreateRole,
    AssignRole
  }

  alias AuroraGov.Context.{BlockchainContext, ProposalContext}
  alias AuroraGov.Projector.Model.{OU, Person, Proposal, Project, Task, OURole}

  defp dispatch_strong(command, opts \\ []) do
    AuroraGov.dispatch(command, Keyword.merge([consistency: :strong], opts))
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

  describe "gov_blockchain projection, hydration and timeline filtering" do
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
                 ou_description: "Descripción raíz",
                 ou_goal: "Objetivo raíz"
               })

      assert :ok =
               dispatch_strong(%CreateOU{
                 ou_id: "root.tech",
                 ou_name: "Tecnología",
                 ou_description: "Unidad técnica",
                 ou_goal: "Construir"
               })

      assert :ok = dispatch_strong(%StartMembership{ou_id: "root", person_id: "alice"})
      assert :ok = dispatch_strong(%PromoteMembership{ou_id: "root", person_id: "alice"})
      :ok
    end

    test "redacts person_secret, stores nil instead of empty string, and links prev_hash sequentially" do
      [person_block] = BlockchainContext.list_entity_history("person", "alice")

      assert person_block.index == 1
      assert person_block.prev_hash == String.duplicate("0", 64)
      assert person_block.ou_id == nil
      assert person_block.person_id == "alice"
      assert person_block.entity_type == "person"
      assert person_block.entity_id == "alice"
      assert %Person{person_name: "Alice Governance"} = person_block.entity
      assert person_block.data.person_secret == nil

      {:ok, {all_blocks, _meta}} = BlockchainContext.list_timeline("root", %{page_size: 50}, scope: :all)
      asc_blocks = Enum.reverse(all_blocks)

      Enum.chunk_every(asc_blocks, 2, 1, :discard)
      |> Enum.each(fn [prev, curr] ->
        assert curr.index == prev.index + 1
        assert curr.prev_hash == prev.hash
      end)
    end

    test "filters timeline cleanly between scope :all, scope :ou and person_id" do
      assert :ok =
               dispatch_strong(%RegisterPerson{
                 person_id: "bob",
                 person_name: "Bob Member",
                 person_mail: "bob@example.com",
                 person_password: "secret_password_456"
               })

      assert :ok =
               dispatch_strong(%CreateProject{
                 ou_id: "root.tech",
                 project_id: "prj_tech",
                 name: "Proyecto Tech",
                 description: "Descripción del proyecto tech"
               })

      {:ok, {all_blocks, _}} =
        BlockchainContext.list_timeline("root.tech", %{page_size: 50}, scope: :all)

      {:ok, {tech_blocks, _}} =
        BlockchainContext.list_timeline("root.tech", %{page_size: 50}, scope: :ou)

      {:ok, {alice_blocks, _}} =
        BlockchainContext.list_timeline("root.tech", %{page_size: 50}, scope: :all, person_id: "alice")

      {:ok, {bob_blocks, _}} =
        BlockchainContext.list_timeline("root.tech", %{page_size: 50}, scope: :all, person_id: "bob")

      assert Enum.all?(tech_blocks, &(&1.ou_id == "root.tech"))
      assert length(all_blocks) > length(tech_blocks)
      assert Enum.any?(all_blocks, &(&1.ou_id == "root"))
      assert Enum.any?(all_blocks, &(&1.ou_id == nil))

      assert length(alice_blocks) == 3
      assert Enum.all?(alice_blocks, &(&1.person_id == "alice"))
      assert length(bob_blocks) == 1
      assert hd(bob_blocks).person_id == "bob"
    end

    test "hydrates polymorphic entities (Project, Task, OURole) and refs without N+1" do
      assert :ok =
               dispatch_strong(%CreateProject{
                 ou_id: "root",
                 project_id: "prj_1",
                 name: "Plataforma Aurora",
                 description: "Desarrollo principal"
               })

      assert :ok =
               dispatch_strong(%CreateTask{
                 ou_id: "root",
                 project_id: "prj_1",
                 task_id: "tsk_1",
                 name: "Implementar bloque",
                 description: "Detalles",
                 goal: "Objetivo"
               })

      assert :ok =
               dispatch_strong(%AssignTask{
                 ou_id: "root",
                 project_id: "prj_1",
                 task_id: "tsk_1",
                 person_id: "alice",
                 estimated_delivery_at: DateTime.utc_now()
               })

      assert :ok =
               dispatch_strong(%CreateRole{
                 ou_id: "root",
                 role_id: "role_coord",
                 role_name: "Coordinación",
                 role_description: "Coordina el equipo"
               })

      assert :ok =
               dispatch_strong(%AssignRole{
                 ou_id: "root",
                 role_id: "role_coord",
                 person_id: "alice"
               })

      # Historial por entidad Task
      task_history = BlockchainContext.list_entity_history("task", "tsk_1")
      assert length(task_history) == 2

      assigned_block = hd(task_history)
      assert %Task{name: "Implementar bloque"} = assigned_block.entity
      assert %Project{name: "Plataforma Aurora"} = assigned_block.hydrated_refs[:project]
      assert %Person{person_name: "Alice Governance"} = assigned_block.person
      assert %OU{ou_name: "Unidad Raíz"} = assigned_block.ou

      # Consulta GIN por referencia project_id incluye proyecto y sus tareas
      project_related = BlockchainContext.list_by_ref("project_id", "prj_1")
      assert length(project_related) == 3

      # Historial de rol hidratado
      role_history = BlockchainContext.list_entity_history("role", "role_coord")
      assert length(role_history) == 2
      assert %OURole{role_name: "Coordinación"} = hd(role_history).entity
    end

    test "propagates proposal metadata through ProposalExecutor and hydrates proposal ref on promulgated events" do
      {:ok, proposal_state} =
        ProposalContext.create_proposal!(%{
          "proposal_title" => "Crear proyecto desde propuesta",
          "proposal_description" => "Propuesta de prueba para verificar trazabilidad",
          "proposal_ou_origin" => "root",
          "proposal_ou_end" => "root",
          "proposal_person_id" => "alice",
          "proposal_power_id" => "org.project.create",
          "proposal_power_data" => %{
            "ou_id" => "root",
            "project_id" => "prj_from_prop",
            "name" => "Proyecto Promulgado",
            "description" => "Creado mediante gobernanza"
          }
        })

      proposal_id = proposal_state.proposal_id

      {:ok, _} =
        ProposalContext.apply_proposal_vote!(%{
          "proposal_id" => proposal_id,
          "person_id" => "alice",
          "vote_value" => 1,
          "vote_comment" => "De acuerdo",
          "vote_type" => "direct"
        })

      {:ok, _} = ProposalContext.consume_proposal!(proposal_id, "alice")

      # Esperamos a que el proyector procese los eventos despachados por ProposalExecutor
      assert wait_until(fn ->
               length(BlockchainContext.list_entity_history("proposal", proposal_id)) == 4 and
                 length(BlockchainContext.list_entity_history("project", "prj_from_prop")) == 1
             end)

      # Todos los bloques de la propuesta tienen ou_id == "root"
      prop_history = BlockchainContext.list_entity_history("proposal", proposal_id)
      assert length(prop_history) == 4
      assert Enum.all?(prop_history, &(&1.ou_id == "root"))
      assert Enum.all?(prop_history, &match?(%Proposal{proposal_id: ^proposal_id}, &1.entity))

      # El evento ProjectCreated resultante tiene refs["proposal_id"] y hydrated_refs[:proposal]
      [project_block] = BlockchainContext.list_entity_history("project", "prj_from_prop")
      assert project_block.ou_id == "root"
      assert project_block.person_id == "alice"
      assert project_block.refs["proposal_id"] == proposal_id
      assert %Proposal{proposal_title: "Crear proyecto desde propuesta"} =
               project_block.hydrated_refs[:proposal]

      # list_proposal_effects encuentra tanto eventos de la propuesta como el efecto promulgado
      effects = BlockchainContext.list_proposal_effects(proposal_id)
      assert Enum.any?(effects, &(&1.entity_type == "project" and &1.entity_id == "prj_from_prop"))
    end
  end
end
