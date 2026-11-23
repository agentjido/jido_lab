defmodule JidoMarketplace.Bob do
  @moduledoc """
  Bob the Action Builder - Public API.

  Bob generates Jido Actions from natural language requests using LLM calls,
  compiles them, and hot-loads them into the running BEAM.

  ## Architecture

  Bob is now a thin wrapper around `JidoMarketplace.CodeWriter`, providing
  Action-specific configuration:
  - `ActionPromptProvider` for LLM prompts
  - `Validators.Action` for code validation
  - `ActionStorageAdapter` for versioned storage

  ## Usage

      # Build an action from a request
      {:ok, ctx} = Bob.build("Create an action that adds two numbers")

      # Access the generated module
      ctx.loaded_module.run(%{a: 1, b: 2}, %{})

      # Build with options
      {:ok, ctx} = Bob.build("Multiply two numbers", domain: "math", action_id: "multiply")

      # Build from existing source
      {:ok, ctx} = Bob.build_from_source(source_code, domain: "test")

  ## Legacy API

  The legacy agent-based API (`Bob.new/0`, `Bob.repair/1`) is deprecated.
  Use the simpler functional API instead.
  """

  alias JidoMarketplace.CodeWriter
  alias JidoMarketplace.CodeWriter.{BuildContext, Validators}
  alias JidoMarketplace.Bob.{ActionPromptProvider, ActionStorageAdapter}
  alias JidoMarketplace.Bob.Storage.Memory, as: Storage

  @type build_opts :: [
          domain: String.t(),
          action_id: String.t(),
          module_name: module(),
          mode: BuildContext.mode(),
          max_attempts: pos_integer(),
          storage: boolean()
        ]

  @doc """
  Builds an action from a natural language request using LLM generation.

  ## Options

    * `:domain` - The domain for the action (default: "general")
    * `:action_id` - Action identifier (auto-generated if not provided)
    * `:module_name` - Explicit module name (auto-generated if not provided)
    * `:mode` - Pipeline mode: :full, :preview, :compile_only, :no_load (default: :full)
    * `:max_attempts` - Maximum repair attempts (default: 3)
    * `:storage` - Whether to store the artifact (default: true)

  ## Examples

      {:ok, ctx} = Bob.build("Create an action that increments a counter")
      ctx.loaded_module.run(%{value: 5}, %{})

      {:ok, ctx} = Bob.build("Add two numbers", domain: "math", action_id: "add")
  """
  @spec build(String.t(), build_opts()) ::
          {:ok, BuildContext.t()} | {:error, BuildContext.t()}
  def build(request, opts \\ []) do
    domain = Keyword.get(opts, :domain, "general")
    action_id = Keyword.get(opts, :action_id, generate_action_id())
    module_name = Keyword.get(opts, :module_name) || generate_module_name(domain, action_id)
    mode = Keyword.get(opts, :mode, :full)
    max_attempts = Keyword.get(opts, :max_attempts, 3)
    storage_enabled = Keyword.get(opts, :storage, true)

    artifact = %{
      type: :action,
      id: action_id,
      module_name: module_name,
      virtual_file: virtual_file(domain, action_id)
    }

    params = %{
      request: request,
      artifact: artifact,
      domain: domain,
      prompt_provider: ActionPromptProvider,
      validator_module: Validators.Action,
      storage_module: if(storage_enabled, do: ActionStorageAdapter),
      mode: mode,
      max_attempts: max_attempts
    }

    CodeWriter.generate(params)
  end

  @doc """
  Builds an action from pre-extracted source code.

  Useful when you already have source code and want to validate,
  compile, and load it without LLM generation.

  ## Options

    * `:domain` - The domain for the action (default: "general")
    * `:action_id` - Action identifier (auto-generated if not provided)
    * `:module_name` - Explicit module name (extracted from source if not provided)
    * `:mode` - Pipeline mode (default: :full)
    * `:storage` - Whether to store the artifact (default: true)

  ## Examples

      source = ~S'''
      defmodule MyAction do
        use Jido.Action, name: "my_action", schema: []

        @impl true
        def run(_params, _context), do: {:ok, %{result: :success}}
      end
      '''

      {:ok, ctx} = Bob.build_from_source(source, domain: "test")
  """
  @spec build_from_source(String.t(), build_opts()) ::
          {:ok, BuildContext.t()} | {:error, BuildContext.t()}
  def build_from_source(source, opts \\ []) do
    domain = Keyword.get(opts, :domain, "general")
    action_id = Keyword.get(opts, :action_id, generate_action_id())
    mode = Keyword.get(opts, :mode, :full)
    storage_enabled = Keyword.get(opts, :storage, true)

    module_name =
      Keyword.get(opts, :module_name) ||
        extract_module_name(source) ||
        generate_module_name(domain, action_id)

    artifact = %{
      type: :action,
      id: action_id,
      module_name: module_name,
      virtual_file: virtual_file(domain, action_id)
    }

    build_id = CodeWriter.BuildContext.generate_build_id()

    ctx =
      BuildContext.new(build_id, artifact, domain,
        mode: mode,
        max_attempts: Keyword.get(opts, :max_attempts, 3)
      )

    ctx = %{
      ctx
      | source: source,
        formatted_source: format_source(source),
        validator_module: Validators.Action,
        storage_module: if(storage_enabled, do: ActionStorageAdapter),
        expected_module_name: module_name,
        status: :validating
    }

    run_from_source_pipeline(ctx)
  end

  defp run_from_source_pipeline(ctx) do
    alias JidoMarketplace.CodeWriter.Actions.{
      ValidateSourceAction,
      CompileSourceAction,
      LoadModuleAction,
      StoreArtifactAction
    }

    with {:ok, %{build_context: ctx}} <- ValidateSourceAction.run(%{build_context: ctx}, %{}),
         {:ok, %{build_context: ctx}} <- CompileSourceAction.run(%{build_context: ctx}, %{}),
         {:ok, %{build_context: ctx}} <- LoadModuleAction.run(%{build_context: ctx}, %{}),
         {:ok, %{build_context: ctx}} <- StoreArtifactAction.run(%{build_context: ctx}, %{}) do
      {:ok, BuildContext.complete(ctx)}
    else
      {:error, ctx} -> {:error, ctx}
    end
  end

  @doc """
  List all active actions in storage.
  """
  @spec list_active() :: [map()]
  def list_active do
    Storage.list_active()
  end

  @doc """
  Fetch an action by ID.
  """
  @spec fetch(String.t(), :latest | pos_integer()) :: {:ok, map()} | {:error, :not_found}
  def fetch(action_id, version \\ :latest) do
    Storage.fetch(action_id, version)
  end

  @doc """
  List all versions of an action.
  """
  @spec list_versions(String.t()) :: [map()]
  def list_versions(action_id) do
    Storage.list_versions(action_id)
  end

  @doc """
  Enable or disable an action.
  """
  @spec set_status(String.t(), pos_integer(), :active | :disabled) :: :ok | {:error, term()}
  def set_status(action_id, version, status) do
    Storage.set_status(action_id, version, status)
  end

  @doc """
  Delete a specific version of an action.
  """
  @spec delete(String.t(), pos_integer()) :: :ok | {:error, term()}
  def delete(action_id, version) do
    Storage.delete(action_id, version)
  end

  # --- Legacy API (deprecated) ---

  @doc false
  @deprecated "Use Bob.build/2 instead"
  def new(opts \\ []) do
    JidoMarketplace.Bob.BobAgent.new(opts)
  end

  # --- Private helpers ---

  defp generate_action_id do
    :crypto.strong_rand_bytes(4) |> Base.encode16(case: :lower)
  end

  defp generate_module_name(domain, action_id) do
    domain_part =
      domain
      |> String.split(".")
      |> Enum.map(&Macro.camelize/1)
      |> Enum.join(".")

    suffix = :crypto.strong_rand_bytes(4) |> Base.encode16(case: :lower)

    Module.concat([
      JidoMarketplace.DynamicActions,
      String.to_atom(domain_part),
      String.to_atom("Action__#{action_id}__#{suffix}")
    ])
  end

  defp virtual_file(domain, action_id) do
    "dynamic_actions/#{domain}/#{action_id}.ex"
  end

  defp extract_module_name(source) do
    case Regex.run(~r/defmodule\s+([A-Z][A-Za-z0-9_.]+)/, source) do
      [_, module_string] -> String.to_atom("Elixir.#{module_string}")
      nil -> nil
    end
  end

  defp format_source(source) do
    case Code.format_string!(source) |> IO.iodata_to_binary() do
      formatted -> formatted
    end
  rescue
    _ -> source
  end
end
