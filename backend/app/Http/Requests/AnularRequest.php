<?php

namespace App\Http\Requests;

use Illuminate\Foundation\Http\FormRequest;

/** Anular algo siempre deja dicho por qué. */
class AnularRequest extends FormRequest
{
    /** @return array<string, mixed> */
    public function rules(): array
    {
        return [
            'motivo' => ['required', 'string', 'max:150'],
        ];
    }
}
