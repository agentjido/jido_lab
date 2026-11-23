defmodule Jido.Lab.DurableGoalsCoach.Store do
  use Ash.Resource,
    domain: Jido.Lab.DurableGoalsCoach.Domain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshJido]

  ets do
    private?(false)
  end

  jido do
    persistence_store()
  end
end

defmodule Jido.Lab.DurableGoalsCoach.Domain do
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Jido.Lab.DurableGoalsCoach.Store)
  end
end
