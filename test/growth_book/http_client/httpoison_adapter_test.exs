defmodule GrowthBook.HTTPClient.HTTPoisonAdapterTest do
  use ExUnit.Case, async: false

  alias GrowthBook.HTTPClient.HTTPoisonAdapter

  @url "https://cdn.growthbook.io/api/features/sdk-key"

  setup do
    :meck.new(HTTPoison, [:passthrough, :no_link])
    on_exit(fn -> :meck.unload(HTTPoison) end)
    :ok
  end

  describe "get/1" do
    test "returns the status and raw body of a 200 response" do
      :meck.expect(HTTPoison, :get, fn @url ->
        {:ok, %HTTPoison.Response{status_code: 200, body: ~s({"features": {}}), headers: []}}
      end)

      assert HTTPoisonAdapter.get(@url) == {:ok, 200, ~s({"features": {}})}
    end

    test "returns a non-200 status with its body instead of an error" do
      :meck.expect(HTTPoison, :get, fn @url ->
        {:ok, %HTTPoison.Response{status_code: 404, body: "missing"}}
      end)

      assert HTTPoisonAdapter.get(@url) == {:ok, 404, "missing"}
    end

    test "unwraps the reason of an HTTPoison error" do
      :meck.expect(HTTPoison, :get, fn @url -> {:error, %HTTPoison.Error{reason: :timeout}} end)

      assert HTTPoisonAdapter.get(@url) == {:error, :timeout}
    end
  end
end
