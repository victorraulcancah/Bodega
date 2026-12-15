{{-- El mismo verde de la app. Dompdf no entiende flex: todo va en tablas. --}}
<style>
    @page { margin: 26pt 28pt; }
    body { margin: 0; font-family: Helvetica; font-size: 9.5pt; color: #10231c; line-height: 1.3; }
    table { width: 100%; border-collapse: collapse; }
    td, th { vertical-align: top; }
    .derecha { text-align: right; }
    .centro { text-align: center; }
    .fuerte { font-weight: bold; }
    .tenue { color: #5b736a; }
    .rotulo { font-size: 7.5pt; color: #047857; font-weight: bold; text-transform: uppercase; }

    .cabecera { background: #047857; color: #ffffff; border-radius: 12pt; padding: 14pt; }
    .negocio { font-size: 18pt; font-weight: bold; margin-bottom: 3pt; }
    .numero { background: #ffffff; color: #064e3b; border-radius: 9pt; padding: 10pt; text-align: center; }

    .tarjeta { border: 1px solid #c9e7da; background: #f2fbf7; border-radius: 10pt; padding: 10pt 12pt; margin-top: 10pt; }
    .dato { margin-top: 1pt; margin-bottom: 5pt; }

    .items { margin-top: 12pt; }
    .items th { background: #064e3b; color: #ffffff; padding: 7pt 6pt; font-size: 8pt; text-align: left; text-transform: uppercase; }
    .items td { border-bottom: 1px solid #dcefe6; padding: 7pt 6pt; }
    .items tr.par td { background: #f6fcf9; }
    .items th.derecha, .items td.derecha { text-align: right; }

    .totales td { padding: 3pt 10pt; }
    .total { background: #047857; color: #ffffff; border-radius: 9pt; padding: 9pt 10pt; margin-top: 6pt; }
    .total td { font-size: 14pt; font-weight: bold; vertical-align: middle; }

    .aviso { border: 1.5px solid #b91c1c; color: #b91c1c; background: #fef2f2; border-radius: 9pt; padding: 7pt; margin-top: 10pt; font-weight: bold; text-align: center; }
    .gracias { margin-top: 14pt; text-align: center; color: #047857; font-weight: bold; }
</style>
