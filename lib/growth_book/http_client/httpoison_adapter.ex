defmodule GrowthBook.HTTPClient.HTTPoisonAdapter do
  @moduledoc """
  Default `GrowthBook.HTTPClient`, backed by HTTPoison. Requires the `:httpoison` dependency.
  """

  @behaviour GrowthBook.HTTPClient

  # :httpoison is optional, so this module must compile without it. Its structs are matched by
  # name for the same reason.
  @compile {:no_warn_undefined, HTTPoison}

  @impl GrowthBook.HTTPClient
  def get(url) do
    case HTTPoison.get(url) do
      {:ok, %{__struct__: HTTPoison.Response, status_code: status, body: body}} ->
        {:ok, status, body}

      {:error, %{__struct__: HTTPoison.Error, reason: reason}} ->
        {:error, reason}
    end
  end
end
