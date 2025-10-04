{
  pkgs,
  python,
  setuptools,
  ...
}:

python.pkgs.buildPythonPackage rec {
  pname = "flask-basicauth";
  version = "0.2.0";
  pyproject = true;

  src = pkgs.fetchFromGitHub {
    owner = "jpvanhal";
    repo = "flask-basicauth";
    rev = "v${version}";
    sha256 = "sha256-p9/IfnsOlL8EMxqQ/8J7VdJa8bMpkDHaX2ZLE3k/uFw=";
  };

  propagatedBuildInputs = with python.pkgs; [
    flask
  ];

  nativeBuildInputs = [ setuptools ];
}
