# cekaur

`cekaur` adalah utilitas baris perintah sederhana untuk memeriksa apakah Arch User Repository (AUR) sedang online dan dapat dijangkau.

## Fitur

- Cek status AUR dengan cepat.
- Opsi output dalam format JSON untuk integrasi dengan skrip lain.
- Mode *verbose* untuk menampilkan informasi *header* HTTP.
- Diimplementasikan dalam Haskell dan Bash.

## Instalasi

### Dari Repositori Git

1.  **Klon repositori:**

    ```bash
    git clone https://github.com/username/cekaur.git
    cd cekaur
    ```

2.  **Instalasi (Haskell):**

    Pastikan Anda memiliki [GHC](https://www.haskell.org/ghc/) dan [Cabal](https://www.haskell.org/cabal/) terinstal.

    ```bash
    cabal update
    cabal install
    ```

    Ini akan menginstal *executable* `cekaur` ke direktori `~/.cabal/bin`.

### Skrip Bash

Jika Anda tidak ingin menginstal versi Haskell, Anda dapat menggunakan skrip Bash yang tersedia.

```bash
./check_aur.sh
```

## Penggunaan

### Versi Haskell

```bash
cekaur [OPTIONS]
```

### Opsi

- `-v`, `--verbose`: Mengaktifkan output *verbose*.
- `-j`, `--json`: Mengaktifkan output dalam format JSON.

### Contoh

- **Cek status dasar:**

  ```bash
  $ cekaur
  AUR is up and running (HTTP status: 200).
  ```

- **Cek status dengan output *verbose*:**

  ```bash
  $ cekaur --verbose
  Verbose mode enabled.
  Checking status of: https://aur.archlinux.org
  ---
  HTTP/2 200 OK
  ... (header lainnya) ...
  ---
  AUR is up and running (HTTP status: 200).
  ```

- **Cek status dengan output JSON:**

  ```bash
  $ cekaur --json
  {"status":"up","http_code":200}
  ```

### Skrip Bash

Skrip Bash mendukung opsi yang sama dengan versi Haskell.

```bash
./check_aur.sh [--verbose] [--json]
```

## Lisensi

Proyek ini dilisensikan di bawah Lisensi MIT. Lihat file `LICENSE` untuk detailnya.
