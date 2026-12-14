defmodule GrowthBook.FeatureRepositoryHTTPClientTest do
  use ExUnit.Case, async: false

  @moduletag :capture_log

  alias GrowthBook.FeatureRepository

  @await_timeout 1_000

  defmodule TransportError do
    defexception [:reason]

    @impl true
    def message(%{reason: reason}), do: "transport failed: #{inspect(reason)}"
  end

  # get/1 runs inside the FeatureRepository process, so the current response is shared through
  # :persistent_term rather than the test process dictionary.
  defmodule SwitchableClient do
    @behaviour GrowthBook.HTTPClient

    @key {__MODULE__, :response}

    def respond_with(response_fun), do: :persistent_term.put(@key, response_fun)
    def reset, do: :persistent_term.erase(@key)

    @impl true
    def get(url), do: :persistent_term.get(@key).(url)
  end

  setup do
    previous = Application.fetch_env(:growthbook, :http_client)

    on_exit(fn ->
      SwitchableClient.reset()

      case previous do
        {:ok, value} -> Application.put_env(:growthbook, :http_client, value)
        :error -> Application.delete_env(:growthbook, :http_client)
      end
    end)

    :ok
  end

  defp features_body(feature_keys) do
    features = Map.new(feature_keys, &{&1, %{"defaultValue" => true}})
    Jason.encode!(%{"features" => features})
  end

  defp stub_client_response(response_fun) do
    SwitchableClient.respond_with(response_fun)
    Application.put_env(:growthbook, :http_client, SwitchableClient)
  end

  defp start_repository do
    start_supervised!(
      {FeatureRepository,
       client_key: "sdk-key", api_host: "https://cdn.growthbook.io", refresh_strategy: :manual}
    )
  end

  defp await_failure_message(pid) do
    assert {:error, message} = FeatureRepository.await_initialization(pid, @await_timeout)
    message
  end

  describe "a client implementing the GrowthBook.HTTPClient behaviour" do
    test "requests the features endpoint of the configured host and client key" do
      test_pid = self()

      stub_client_response(fn url ->
        send(test_pid, {:requested, url})
        {:ok, 200, features_body(["feature-a"])}
      end)

      pid = start_repository()

      assert FeatureRepository.await_initialization(pid, @await_timeout) == :ok
      assert_received {:requested, url}
      assert url == "https://cdn.growthbook.io/api/features/sdk-key"
    end

    test "loads the features of a 200 response" do
      stub_client_response(fn _url -> {:ok, 200, features_body(["feature-a", "feature-b"])} end)
      pid = start_repository()

      assert FeatureRepository.await_initialization(pid, @await_timeout) == :ok

      assert FeatureRepository.get_features() |> Map.keys() |> Enum.sort() == [
               "feature-a",
               "feature-b"
             ]
    end

    for status <- [201, 204, 301, 404, 503] do
      test "fails initialization on status #{status}" do
        stub_client_response(fn _url -> {:ok, unquote(status), features_body(["feature-a"])} end)
        pid = start_repository()

        assert await_failure_message(pid) == "API request failed with status #{unquote(status)}"
      end
    end

    test "fails initialization with the inspected reason of a transport error" do
      stub_client_response(fn _url -> {:error, :econnrefused} end)
      pid = start_repository()

      assert await_failure_message(pid) == "HTTP request failed: :econnrefused"
    end

    test "fails initialization with the whole exception struct used as error reason" do
      error = %TransportError{reason: :timeout}
      stub_client_response(fn _url -> {:error, error} end)
      pid = start_repository()

      assert await_failure_message(pid) == "HTTP request failed: " <> inspect(error)
    end

    test "requires a decryption key for an encrypted payload" do
      stub_client_response(fn _url ->
        {:ok, 200, Jason.encode!(%{"encryptedFeatures" => "abc.def"})}
      end)

      pid = start_repository()

      assert await_failure_message(pid) == "Decryption key required for encrypted features"
    end
  end

  describe "a refresh failure" do
    test "keeps the previously loaded features" do
      stub_client_response(fn _url -> {:ok, 200, features_body(["feature-a"])} end)
      pid = start_repository()
      assert FeatureRepository.await_initialization(pid, @await_timeout) == :ok

      test_pid = self()

      SwitchableClient.respond_with(fn _url ->
        send(test_pid, :refresh_attempted)
        {:error, :timeout}
      end)

      FeatureRepository.refresh()

      assert_receive :refresh_attempted, @await_timeout
      assert FeatureRepository.get_features() |> Map.keys() == ["feature-a"]
    end
  end

  describe "the default HTTPoison adapter" do
    setup do
      Application.delete_env(:growthbook, :http_client)
      :meck.new(HTTPoison, [:passthrough, :no_link])
      on_exit(fn -> :meck.unload(HTTPoison) end)
      :ok
    end

    test "loads the features HTTPoison returns when no client is configured" do
      :meck.expect(HTTPoison, :get, fn _url ->
        {:ok, %HTTPoison.Response{status_code: 200, body: features_body(["feature-a"])}}
      end)

      pid = start_repository()

      assert FeatureRepository.await_initialization(pid, @await_timeout) == :ok
      assert FeatureRepository.get_features() |> Map.keys() == ["feature-a"]
    end
  end
end
