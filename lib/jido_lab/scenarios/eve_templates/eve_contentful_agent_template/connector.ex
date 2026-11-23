defmodule Jido.Lab.EveTemplates.EveContentfulAgentTemplate.PublishEntry do
  alias Jido.Connect.Error
  alias Jido.Lab.EveTemplates.EveContentfulAgentTemplate.Fixture

  def run(%{entry: entry, version: version}, %{
        credentials: %{api_key: token},
        provider_client: store
      }) do
    case Req.put(Fixture.url(entry),
           auth: {:bearer, token},
           headers: [{"x-contentful-version", Integer.to_string(version)}],
           plug: {Fixture, store},
           retry: false
         ) do
      {:ok, %{status: 200, body: body}} ->
        {:ok, %{publication: body}}

      {:ok, %{status: 409}} ->
        {:error,
         Error.provider("The CMS entry version changed", status: 409, reason: :version_conflict)}

      {:ok, %{status: status}} ->
        {:error, Error.provider("The CMS rejected publication", status: status)}

      {:error, reason} ->
        {:error, Error.provider("The CMS request failed", reason: reason)}
    end
  end
end

defmodule Jido.Lab.EveTemplates.EveContentfulAgentTemplate.Connector do
  use Jido.Connect

  alias Jido.Lab.EveTemplates.EveContentfulAgentTemplate.PublishEntry

  integration do
    id(:lab_contentful)
    name("Contentful Lab fixture")
  end

  auth do
    api_key :editor_token do
      default?(true)
      owner(:app_user)
      subject(:user)
      credential_fields([:api_key])
      lease_fields([:api_key])
      scopes(["entries:publish"])
    end
  end

  actions do
    action :publish do
      id("contentful.entry.publish")
      resource(:entry)
      verb(:update)
      data_classification(:workspace_content)
      handler(PublishEntry)
      effect(:external_write, confirmation: :always)

      access do
        auth(:editor_token)
        scopes(["entries:publish"])
      end

      input do
        field(:entry, :string, required?: true)
        field(:version, :integer, required?: true)
      end

      output do
        field(:publication, :map)
      end
    end
  end
end
