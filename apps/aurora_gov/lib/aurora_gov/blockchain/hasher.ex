defmodule AuroraGov.Blockchain.Hasher do
  @moduledoc """
  Módulo encargado de generar huellas digitales criptográficas (SHA-256)
  deterministas para los eventos del sistema.
  """

  @doc """
  Recibe un struct de evento o un mapa ya sanitizado y devuelve su Hash SHA-256
  en formato hexadecimal minúscula usando JSON canónico (llaves ordenadas).
  """
  def hash_event(%_struct{} = event_struct) do
    event_struct
    |> Map.from_struct()
    |> hash_event()
  end

  def hash_event(%{} = payload) do
    payload
    |> Map.drop([:__meta__, :__struct__])
    |> canonicalize()
    |> Jason.encode!()
    |> hash_string()
  end

  @doc """
  Combina el hash del payload con el hash del bloque anterior para producir
  el hash encadenado del bloque actual.
  """
  def chain_hash(payload_hash, prev_hash) do
    :crypto.hash(:sha256, payload_hash <> prev_hash)
    |> Base.encode16()
  end

  defp canonicalize(%_struct{} = struct), do: struct

  defp canonicalize(%{} = map) do
    map
    |> Enum.map(fn {k, v} -> {to_string(k), canonicalize(v)} end)
    |> Enum.sort_by(fn {k, _v} -> k end)
    |> Jason.OrderedObject.new()
  end

  defp canonicalize(list) when is_list(list) do
    Enum.map(list, &canonicalize/1)
  end

  defp canonicalize(other), do: other

  defp hash_string(data) do
    :crypto.hash(:sha256, data)
    |> Base.encode16(case: :lower)
  end
end
