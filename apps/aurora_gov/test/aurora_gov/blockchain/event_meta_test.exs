defmodule AuroraGov.Blockchain.EventMetaTest do
  use ExUnit.Case, async: true

  alias AuroraGov.Blockchain.{EventMeta, Hasher}
  alias AuroraGov.Event.{
    PersonRegistered,
    OUCreated,
    ProposalCreated,
    VoteEmited,
    ProposalExecuted,
    TaskAssigned,
    ProjectTransferred,
    LedgerCreated,
    TransactionRecorded
  }

  describe "EventMeta.extract/1" do
    test "redacts person_secret on PersonRegistered and keeps ou_id nil" do
      event = %PersonRegistered{
        person_id: "alice",
        person_name: "Alice",
        person_mail: "alice@example.com",
        person_secret: "$pbkdf2-sha512$supersecret"
      }

      meta = EventMeta.extract(event)

      assert meta.entity_type == "person"
      assert meta.entity_id == "alice"
      assert meta.person_id == "alice"
      assert meta.ou_id == nil
      assert :person_secret in meta.redacted_fields
    end

    test "extracts proposal axes and refs on ProposalCreated and VoteEmited" do
      created = %ProposalCreated{
        proposal_id: "prop_1",
        proposal_title: "Crear proyecto",
        proposal_ou_start_id: "root",
        proposal_ou_end_id: "root.tech",
        proposal_owner_id: "alice",
        proposal_power_id: "org.project.create"
      }

      meta = EventMeta.extract(created)
      assert meta.entity_type == "proposal"
      assert meta.entity_id == "prop_1"
      assert meta.ou_id == "root.tech"
      assert meta.person_id == "alice"
      assert meta.refs["ou_start_id"] == "root"
      assert meta.refs["ou_end_id"] == "root.tech"
      assert meta.refs["power_id"] == "org.project.create"
      assert meta.refs["proposal_id"] == "prop_1"

      vote = %VoteEmited{
        proposal_id: "prop_1",
        ou_id: "root.tech",
        person_id: "bob",
        vote_id: "vote_1",
        vote_value: 1
      }

      vote_meta = EventMeta.extract(vote)
      assert vote_meta.entity_type == "proposal"
      assert vote_meta.entity_id == "prop_1"
      assert vote_meta.ou_id == "root.tech"
      assert vote_meta.person_id == "bob"
      assert vote_meta.refs["vote_id"] == "vote_1"
    end

    test "extracts person_id and ou_id on ProposalExecuted" do
      executed = %ProposalExecuted{
        proposal_id: "prop_1",
        ou_id: "root.tech",
        person_id: "alice",
        proposal_power_id: "org.project.create"
      }

      meta = EventMeta.extract(executed)
      assert meta.entity_type == "proposal"
      assert meta.entity_id == "prop_1"
      assert meta.ou_id == "root.tech"
      assert meta.person_id == "alice"
    end

    test "extracts secondary refs on TaskAssigned, ProjectTransferred, LedgerCreated and TransactionRecorded" do
      task_meta =
        EventMeta.extract(%TaskAssigned{
          ou_id: "root",
          project_id: "prj_1",
          task_id: "tsk_1",
          person_id: "alice"
        })

      assert task_meta.entity_type == "task"
      assert task_meta.entity_id == "tsk_1"
      assert task_meta.refs == %{"task_id" => "tsk_1", "project_id" => "prj_1"}

      transfer_meta =
        EventMeta.extract(%ProjectTransferred{
          ou_id: "root",
          project_id: "prj_1",
          destination_ou_id: "root.ops"
        })

      assert transfer_meta.refs["destination_ou_id"] == "root.ops"

      ou_ledger_meta =
        EventMeta.extract(%LedgerCreated{
          ledger_id: "led_1",
          owner_id: "root",
          owner_type: :ou,
          resource_id: "res_usd"
        })

      assert ou_ledger_meta.ou_id == "root"
      assert ou_ledger_meta.person_id == nil
      assert ou_ledger_meta.refs["resource_id"] == "res_usd"

      tx_meta =
        EventMeta.extract(%TransactionRecorded{
          transaction_id: "tx_1",
          reference_id: "ref_1",
          entries: [
            %{ledger_id: "led_1", resource_id: "res_usd", amount: "-10"},
            %{ledger_id: "led_2", resource_id: "res_usd", amount: "10"}
          ]
        })

      assert tx_meta.entity_type == "transaction"
      assert tx_meta.entity_id == "tx_1"
      assert tx_meta.refs["ledger_ids"] == ["led_1", "led_2"]
      assert tx_meta.refs["resource_ids"] == ["res_usd"]
    end

    test "fallback Any returns nil instead of empty strings" do
      meta = EventMeta.extract(%{ou_id: "", person_id: nil})
      assert meta.ou_id == nil
      assert meta.person_id == nil
      assert meta.is_visible == true
    end
  end

  describe "Hasher canonical determinism" do
    test "produces identical hash regardless of map key insertion order" do
      map_a = %{"b" => 2, "a" => 1, "nested" => %{"z" => 9, "c" => 3}}
      map_b = %{"nested" => %{"c" => 3, "z" => 9}, "a" => 1, "b" => 2}

      assert Hasher.hash_event(map_a) == Hasher.hash_event(map_b)
    end

    test "hashes structs consistently with their map representation" do
      event = %OUCreated{ou_id: "root", ou_name: "Root", ou_goal: "Goal", ou_description: "Desc"}
      assert Hasher.hash_event(event) == Hasher.hash_event(Map.from_struct(event))
    end
  end
end
