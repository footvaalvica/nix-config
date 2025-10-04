{
  pkgs,
  python,
  setuptools,
  ...
}:

python.pkgs.buildPythonPackage rec {
  pname = "uwsgi-tools";
  version = "1.1.1";
  pyproject = true;

  src = pkgs.fetchFromGitHub {
    owner = "andreif";
    repo = "uwsgi-tools";
    rev = version;
    hash = "sha256-AKKk15pbhWGGPho3GDqPqSsN6HUdycr2OLPF3w8p/fM=";
  };

  propagatedBuildInputs = [ ];

  nativeBuildInputs = [ setuptools ];
}
