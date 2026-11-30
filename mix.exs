defmodule Macaw.Layers.MixProject do
  use Mix.Project

  @source_url "https://github.com/dcoai/macaw_layers"
  @version "0.5.0"

  def project do
    [
      app: :macaw_layers,
      version: @version,
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      # A publish has every vendored family script the reference's current one (#38,
      # spec/00 §4), and is of the clean, pushed release tag (dco-tek/macaw/macaw#190).
      aliases: [
        "hex.publish": [
          "cmd elixir ci/vendored.exs --reference",
          "cmd elixir ci/release_guard.exs #{@version}",
          "hex.publish"
        ]
      ],
      description:
        "Macaw's document layer: the document kernel, fragments and stacking, stores and themes.",
      source_url: @source_url,
      package: package(),
      docs: [
        main: "readme",
        extras: ["README.md", "CHANGELOG.md"],
        source_ref: "v#{@version}",
        logo: "brand/logo/macaw_scarlet.svg",
        assets: %{"brand/logo" => "brand/logo"}
      ]
    ]
  end

  def application, do: [extra_applications: [:logger]]

  # `test/support` holds the test fragment types (spec/02, spec/03), the CSS color evaluator
  # and macaw_frame's color interpolators (spec/04), compiled in test only.
  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  # Published on Hex from its public home, mirrored from GitLab (dco-tek/macaw/macaw#155).
  defp package do
    [
      licenses: ["MIT"],
      links: %{
        "GitHub" => @source_url,
        "Changelog" => "https://hexdocs.pm/macaw_layers/changelog.html"
      },
      files: ~w(lib spec mix.exs README.md LICENSE CHANGELOG.md .formatter.exs)
    ]
  end

  defp deps do
    [
      # What every Macaw package shares: names, vocabularies, faults, version lines, the
      # canonical encoding and digest, optional callbacks (spec/00 §4, macaw#478). By git
      # until the family's release; CI fetches it with the job's token (.gitlab-ci.yml).
      {:macaw_base,
       git: "git@gitlab.conet.yarina.org:dco-tek/macaw/macaw_base.git",
       ref: "3da126d35435f7a44625d5063780258964c8bec1"},
      {:stream_data, "~> 1.1", only: :test},
      # Docs for Hex (macaw_compose#155); dev only.
      {:ex_doc, "~> 0.34", only: :dev, runtime: false},
      # Spec, tests and code kept aligned (macaw_compose spec/00 §4.1); dev/test only.
      {:surfex, "~> 0.13.0", only: [:dev, :test], runtime: false}
    ]
  end
end
