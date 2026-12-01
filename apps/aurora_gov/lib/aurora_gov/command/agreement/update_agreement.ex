defmodule AuroraGov.Command.UpdateAgreement do
  use AuroraGov.Command,
    gov_power: [
      id: "org.agreement.update",
      name: "Actualizar acuerdo",
      description:
        "Permite actualizar el título, las fechas de vigencia o el texto de un acuerdo existente",
      category: :agreement
    ],
    fields: [
      ou_id: [
        command_type: :string,
        source: {:context, :end_ou_id}
      ],
      agreement_id: [
        command_type: :string,
        label: "Acuerdo",
        form_type: :agreement_search,
        source: :user
      ],
      title: [
        command_type: :string,
        label: "Título del acuerdo",
        form_type: :text,
        source: :user
      ],
      valid_from: [
        command_type: :date,
        label: "Fecha de validez / inicio",
        form_type: :date,
        source: :user
      ],
      valid_until: [
        command_type: :date,
        label: "Fecha de finalización (opcional)",
        description: "Déjalo vacío si el acuerdo tiene vigencia indefinida",
        form_type: :date,
        source: :user
      ],
      body: [
        command_type: :string,
        label: "Texto del acuerdo",
        description: "Soporta formato Markdown (# títulos, **negrita**, listas y citas)",
        form_type: :markdown,
        source: :user
      ]
    ]

  def handle_validate(changeset, _opts) do
    changeset
    |> validate_required([:ou_id, :agreement_id, :title, :valid_from, :body])
    |> validate_length(:title, min: 3, max: 150)
    |> validate_length(:body, min: 10)
    |> validate_date_range()
  end

  defp validate_date_range(changeset) do
    valid_from = get_field(changeset, :valid_from)
    valid_until = get_field(changeset, :valid_until)

    if valid_from && valid_until && Date.compare(valid_until, valid_from) == :lt do
      add_error(
        changeset,
        :valid_until,
        "debe ser igual o posterior a la fecha de inicio"
      )
    else
      changeset
    end
  end
end
