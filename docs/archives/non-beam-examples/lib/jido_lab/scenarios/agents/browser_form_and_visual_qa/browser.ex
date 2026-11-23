defmodule Jido.Lab.BrowserFormAndVisualQA.Browser do
  @moduledoc false

  def run(request) do
    if node = System.find_executable("node") do
      script = Application.app_dir(:jido_lab, "priv/lab_browser/run.mjs")

      case System.cmd(node, [script, Jason.encode!(request)], stderr_to_stdout: true) do
        {output, 0} -> Jason.decode(output)
        {output, _status} -> {:error, {:browser_process, String.trim(output)}}
      end
    else
      {:error, :node_required_for_browser_fixture}
    end
  end
end
