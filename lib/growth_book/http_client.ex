defmodule GrowthBook.HTTPClient do
  @moduledoc """
  Behaviour for the HTTP client used to fetch features from the GrowthBook API.

  Configure the client with `config :growthbook, http_client: MyApp.GrowthBookHTTPClient`.
  The default is `GrowthBook.HTTPClient.HTTPoisonAdapter`, which requires the `:httpoison`
  dependency.

  `c:get/1` returns the raw, undecoded response body. Timeouts, retries, redirects and request
  headers are the client's own policy. `get/1` runs inside the `GrowthBook.FeatureRepository`
  process, and `GrowthBook.FeatureRepository.get_features/0` waits for it with the default 5 second
  `GenServer.call/2` timeout: a slower request makes the caller exit. The default adapter uses
  HTTPoison's defaults (8 second connect and 5 second receive timeouts).

  `get/1` must return `{:ok, status, body}` or `{:error, reason}`, or raise. A raised exception becomes an
  `{:error, "Unexpected error: ..."}` result, but an exit or a throw crashes the
  `GrowthBook.FeatureRepository` process.
  """

  @callback get(url :: String.t()) ::
              {:ok, status :: non_neg_integer(), body :: binary()} | {:error, reason :: term()}
end
