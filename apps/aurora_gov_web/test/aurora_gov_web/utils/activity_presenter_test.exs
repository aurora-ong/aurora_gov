defmodule AuroraGov.Web.Utils.ActivityPresenterTest do
  use ExUnit.Case, async: true

  alias AuroraGov.Web.Utils.ActivityPresenter
  alias AuroraGov.Projector.Model.{Block, Person, OU, Proposal, Project, Task, OURole, Ledger, Resource, Agreement}
  alias AuroraGov.Event.{
    VoteEmited,
    TaskCompleted,
    OURoleAssigned,
    ProjectCreated,
    TransactionRecorded,
    AgreementEnacted,
    AgreementUpdated,
    AgreementRepealed
  }

  test "presents VoteEmited using hydrated proposal entity and navigates to proposal" do
    block = %Block{
      index: 10,
      hash: "ABCDEF123456",
      entity_type: "proposal",
      entity_id: "prop_1",
      ou_id: "root",
      person_id: "alice",
      person: %Person{person_id: "alice", person_name: "Alice"},
      ou: %OU{ou_id: "root", ou_name: "Raíz"},
      entity: %Proposal{proposal_id: "prop_1", proposal_title: "Aprobar presupuesto"},
      refs: %{"proposal_id" => "prop_1"},
      hydrated_refs: %{},
      data: %VoteEmited{proposal_id: "prop_1", ou_id: "root", person_id: "alice", vote_value: 1}
    }

    presented = ActivityPresenter.present(block, "root")

    assert presented.label == "Voto emitido"
    assert presented.description == "Alice votó a favor en «Aprobar presupuesto»."
    assert presented.link == "/app/proposals/prop_1?context=root"
    assert presented.proposal_ref == nil
  end

  test "presents TaskCompleted with hydrated task and project names" do
    block = %Block{
      index: 12,
      hash: "ABCDEF123456",
      entity_type: "task",
      entity_id: "tsk_1",
      ou_id: "root",
      ou: %OU{ou_id: "root", ou_name: "Raíz"},
      entity: %Task{task_id: "tsk_1", name: "Diseñar API"},
      refs: %{"task_id" => "tsk_1", "project_id" => "prj_1"},
      hydrated_refs: %{project: %Project{project_id: "prj_1", name: "Core v2"}},
      data: %TaskCompleted{task_id: "tsk_1", project_id: "prj_1", ou_id: "root"}
    }

    presented = ActivityPresenter.present(block, "root")

    assert presented.label == "Tarea completada"
    assert presented.description == "Se completó la tarea «Diseñar API» en «Core v2»."
    assert presented.link == "/app/tasks/tsk_1?context=root"
  end

  test "presents proposal_ref chip when a domain event was promulgated by a proposal" do
    block = %Block{
      index: 15,
      hash: "ABCDEF123456",
      entity_type: "project",
      entity_id: "prj_9",
      ou_id: "root",
      ou: %OU{ou_id: "root", ou_name: "Raíz"},
      entity: %Project{project_id: "prj_9", name: "Parque Solar"},
      refs: %{"project_id" => "prj_9", "proposal_id" => "prop_9"},
      hydrated_refs: %{proposal: %Proposal{proposal_id: "prop_9", proposal_title: "Crear Parque Solar"}},
      data: %ProjectCreated{ou_id: "root", project_id: "prj_9", name: "Parque Solar"}
    }

    presented = ActivityPresenter.present(block, "root")

    assert presented.description == "Se creó el proyecto «Parque Solar» en Raíz."
    assert presented.link == "/app/projects/prj_9?context=root"
    assert presented.proposal_ref == %{
             id: "prop_9",
             title: "Crear Parque Solar",
             link: "/app/proposals/prop_9?context=root"
           }
  end

  test "presents OURoleAssigned and TransactionRecorded with hydrated entities" do
    role_block = %Block{
      entity_type: "role",
      entity_id: "role_1",
      ou_id: "root",
      ou: %OU{ou_id: "root", ou_name: "Raíz"},
      person: %Person{person_id: "bob", person_name: "Bob"},
      entity: %OURole{role_id: "role_1", role_name: "Tesorería"},
      refs: %{},
      hydrated_refs: %{},
      data: %OURoleAssigned{ou_id: "root", role_id: "role_1", person_id: "bob"}
    }

    role_item = ActivityPresenter.present(role_block, "root")
    assert role_item.description == "Se asignó el rol «Tesorería» a Bob en Raíz."
    assert role_item.link == "/app/roles?context=root"

    tx_block = %Block{
      entity_type: "transaction",
      entity_id: "tx_1",
      ou_id: "root",
      refs: %{"ledger_ids" => ["led_a", "led_b"], "resource_ids" => ["res_1"]},
      hydrated_refs: %{
        ledgers: [%Ledger{ledger_id: "led_a", name: "Caja"}, %Ledger{ledger_id: "led_b", name: "Fondo"}],
        resources: [%Resource{id: "res_1", name: "Pesos"}]
      },
      data: %TransactionRecorded{transaction_id: "tx_1", entries: []}
    }

    tx_item = ActivityPresenter.present(tx_block, "root")
    assert tx_item.description == "Transacción contable registrada entre «Caja» y «Fondo» (Pesos)."
    assert tx_item.link == "/app/ledger/led_a?context=root"
  end

  test "presents agreement lifecycle events with link and proposal ref" do
    enacted_block = %Block{
      entity_type: "agreement",
      entity_id: "agr_1",
      ou_id: "root",
      ou: %OU{ou_id: "root", ou_name: "Raíz"},
      entity: %Agreement{agreement_id: "agr_1", title: "Estatuto Base"},
      refs: %{"agreement_id" => "agr_1", "proposal_id" => "prop_1"},
      hydrated_refs: %{proposal: %Proposal{proposal_id: "prop_1", proposal_title: "Aprobar Estatuto"}},
      data: %AgreementEnacted{ou_id: "root", agreement_id: "agr_1", title: "Estatuto Base", version: 1}
    }

    enacted = ActivityPresenter.present(enacted_block, "root")
    assert enacted.label == "Acuerdo promulgado"
    assert enacted.description == "Se promulgó el acuerdo «Estatuto Base» en Raíz."
    assert enacted.link == "/app/agreements/agr_1?context=root"
    assert enacted.proposal_ref.title == "Aprobar Estatuto"

    updated_block = %{
      enacted_block
      | data: %AgreementUpdated{ou_id: "root", agreement_id: "agr_1", title: "Estatuto Base", version: 2}
    }

    updated = ActivityPresenter.present(updated_block, "root")
    assert updated.label == "Acuerdo actualizado"
    assert updated.description == "Se actualizó el acuerdo «Estatuto Base» (v2) en Raíz."

    repealed_block = %{
      enacted_block
      | data: %AgreementRepealed{ou_id: "root", agreement_id: "agr_1"}
    }

    repealed = ActivityPresenter.present(repealed_block, "root")
    assert repealed.label == "Acuerdo derogado"
    assert repealed.description == "Se derogó el acuerdo «Estatuto Base» en Raíz."
  end
end
