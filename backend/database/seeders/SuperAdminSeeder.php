<?php

namespace Database\Seeders;

use App\Enums\Rol;
use App\Models\User;
use Illuminate\Database\Seeder;
use Illuminate\Support\Str;

class SuperAdminSeeder extends Seeder
{
    public function run(): void
    {
        $email = config('superadmin.email');
        $password = config('superadmin.password');

        if (blank($email) || blank($password)) {
            $this->command?->warn('Define SUPERADMIN_EMAIL y SUPERADMIN_PASSWORD en el .env.');

            return;
        }

        // No sobrescribe la cuenta si ya existe.
        User::firstOrCreate(
            ['email' => Str::lower($email)],
            [
                'name' => config('superadmin.nombre'),
                'password' => $password,
                'rol' => Rol::SuperAdmin,
            ],
        );
    }
}
