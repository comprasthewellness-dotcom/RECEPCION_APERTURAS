# Recepción de insumos de apertura

Página web para que el líder de cada sede marque lo que llega, firme el acta de recepción en el celular y la comparta en PDF por WhatsApp a compras.

- **Página:** GitHub Pages (este repositorio). Cada sede tiene su carpeta (`yanuncay/`).
- **Datos en tiempo real:** Supabase. Lo que una persona marca lo ven al instante las demás que tengan la página abierta.
- **Acceso:** sin PIN. Quien tiene el link de la sede entra y escribe su nombre (queda registrado quién marcó y quién firmó).

## Archivos

| Archivo | Para qué |
|---|---|
| `index.html` | Portada con la lista de sedes |
| `yanuncay/index.html` | Recepción Plaza Yanuncay (lista de ítems y fotos incluidas) |
| `config.js` | URL y clave pública de Supabase |
| `lib/` | Supabase JS 2.45.4, jsPDF 2.5.1, jsPDF-AutoTable 3.8.2 |
| `supabase/esquema.sql` | Tablas, funciones y sedes (se corre una vez; para una sede nueva, agregar su línea y volver a correrlo) |

## Puesta en marcha

1. **Supabase** (supabase.com → New project):
   - SQL Editor → pegar `supabase/esquema.sql` → Run.
   - Project Settings → API: copiar **Project URL** y la clave **anon / publishable** a `config.js`.
2. **GitHub:** subir esta carpeta a un repositorio público → Settings → Pages → *Deploy from a branch* → `main` / root.
3. Abrir `https://<usuario>.github.io/<repositorio>/yanuncay/` en el celular.

## Actualizar la lista cuando cambia el Excel

En la computadora de compras:

```powershell
tools\extraer_items.ps1 -Xlsx "<Excel de la sede>" -Out yanuncay\items.json
tools\armar_html.ps1 -Dir yanuncay -Code YAN -Out github\yanuncay\index.html -Plantilla plantilla_github.html
```

y subir el `index.html` nuevo. Si el Excel cambió el orden de las filas y ya hay actas firmadas, hay que revisar que los ítems sigan coincidiendo antes de publicar.

## Notas

- La clave `anon` es pública por diseño: las tablas no aceptan lecturas ni escrituras directas; todo pasa por las funciones `rx_*`, que solo permiten marcar, firmar y ver actas.
- Anular un acta: Supabase → Table Editor → `rx_actas` → `anulada = true` y el motivo en `anulada_motivo`.
- Un proyecto gratuito de Supabase se pausa tras 7 días sin uso; se reactiva desde el panel.
