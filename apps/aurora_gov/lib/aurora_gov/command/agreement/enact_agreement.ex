defmodule AuroraGov.Command.EnactAgreement do
  use AuroraGov.Command,
    gov_power: [
      id: "org.agreement.enact",
      name: "Promulgar acuerdo",
      description:
        "Permite promulgar un nuevo acuerdo aplicable a la unidad organizacional y a todas sus subunidades",
      category: :agreement
    ],
    fields: [
      ou_id: [
        command_type: :string,
        source: {:context, :end_ou_id}
      ],
      agreement_id: [
        command_type: :string,
        source: :auto
      ],
      title: [
        command_type: :string,
        label: "Título del acuerdo",
        form_type: :text,
        placeholder: "Ej. Política de reuniones semanales",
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
        placeholder: "Redacta los términos y alcances del acuerdo en Markdown...",
        source: :user
      ]
    ]

  def handle_validate(changeset, _opts) do
    changeset
    |> validate_required([:ou_id, :title, :valid_from, :body])
    |> validate_length(:title, min: 3, max: 150)
    |> validate_length(:body, min: 10)
    |> validate_date_range()
    |> build_agreement_id()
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

  defp build_agreement_id(changeset) do
    case get_field(changeset, :agreement_id) do
      nil ->
        put_change(changeset, :agreement_id, Ecto.ShortUUID.generate())

      "" ->
        put_change(changeset, :agreement_id, Ecto.ShortUUID.generate())

      _ ->
        changeset
    end
  end
end
