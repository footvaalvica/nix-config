{
  pkgs,
  python,
  setuptools,
  ...
}:

python.pkgs.buildPythonPackage rec {
  pname = "flask-apscheduler";
  version = "1.13.1";
  pyproject = true;

  src = pkgs.fetchFromGitHub {
    owner = "viniciuschiele";
    repo = "flask-apscheduler";
    rev = version;
    sha256 = "sha256-0gZueUuBBpKGWE6OCJiJL/EEIMqCVc3hgLKwIWFuSZI=";
  };

  propagatedBuildInputs = with python.pkgs; [
    flask
    apscheduler
    python-dateutil
  ];

  nativeBuildInputs = [ setuptools ];
}
