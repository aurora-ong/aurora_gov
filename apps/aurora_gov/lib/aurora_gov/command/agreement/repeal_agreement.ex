defmodule AuroraGov.Command.RepealAgreement do
  use AuroraGov.Command,
    gov_power: [
      id: "org.agreement.repeal",
      name: "Derogar acuerdo",
      description: "Permite derogar un acuerdo existente, dejándolo sin efecto en la unidad y sus subunidades",
      category: :agreement
    ],
    fields: [
      ou_id: [
        command_type: :string,
        source: {:context, :end_ou_id}
      ],
      agreement_id: [
        command_type: :string,
        label: "Acuerdo a derogar",
        form_type: :agreement_search,
        source: :user
      ]
    ]

  def handle_validate(changeset, _opts) do
    changeset
    |> validate_required([:ou_id, :agreement_id])
  end
end
