# cekaur

`cekaur` is a simple command-line utility to check if the Arch User Repository (AUR) is online and reachable. It is implemented in both Haskell and Bash, providing a lightweight and efficient way to check the AUR status.

## Features

- **Fast AUR Status Check**: Quickly check if the AUR is online.
- **JSON Output**: Option to output the status in JSON format for easy integration with other scripts.
- **Verbose Mode**: Display detailed HTTP header information for debugging purposes.
- **Dual Implementation**: Available as a robust Haskell executable and a simple Bash script.

## Installation

### From Git Repository

1.  **Clone the repository:**

    ```bash
    git clone https://github.com/username/cekaur.git
    cd cekaur
    ```

2.  **Install (Haskell):**

    Ensure you have [GHC](https://www.haskell.org/ghc/) and [Cabal](https://www.haskell.org/cabal/) installed.

    ```bash
    cabal update
    cabal install
    ```

    This will install the `cekaur` executable to `~/.cabal/bin`.

### Bash Script

If you prefer not to install the Haskell version, you can use the provided Bash script.

```bash
./check_aur.sh
```

## Usage

### Haskell Version

```bash
cekaur [OPTIONS]
```

### Options

- `-v`, `--verbose`: Enable verbose output.
- `-j`, `--json`: Enable JSON output.

### Examples

- **Basic Status Check:**

  ```bash
  $ cekaur
  AUR is up and running (HTTP status: 200).
  ```

- **Verbose Status Check:**

  ```bash
  $ cekaur --verbose
  Verbose mode enabled.
  Checking status of: https://aur.archlinux.org
  ---
  HTTP/2 200 OK
  ... (other headers) ...
  ---
  AUR is up and running (HTTP status: 200).
  ```

- **JSON Status Check:**

  ```bash
  $ cekaur --json
  {"status":"up","http_code":200}
  ```

### Bash Script

The Bash script supports the same options as the Haskell version.

```bash
./check_aur.sh [--verbose] [--json]
```

## License

This project is licensed under the MIT License. See the `LICENSE` file for details.