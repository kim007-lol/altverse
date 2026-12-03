"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { toast } from "sonner";
import { api } from "@/lib/api";
import { useAuthStore } from "@/lib/auth-store";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { BookOpen } from "lucide-react";

export default function LoginPage() {
  const router = useRouter();
  const setAuth = useAuthStore((s) => s.setAuth);
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [loading, setLoading] = useState(false);

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault();
    setLoading(true);
    try {
      const { data } = await api.post("/auth/login", { email, password });
      const user = data.data?.user ?? data.data;
      const token = data.data?.access_token ?? data.data?.token;
      const refreshToken = data.data?.refresh_token;

      if (!token) {
        toast.error("Login response did not include a token.");
        return;
      }

      if (user?.role !== "admin") {
        void api
          .post("/auth/logout", undefined, {
            headers: { Authorization: `Bearer ${token}` },
          })
          .catch(() => {});
        toast.error("Access denied: admin accounts only.");
        return;
      }

      setAuth(user, token, refreshToken);
      router.push("/dashboard");
    } catch (err: unknown) {
      const axErr = err as {
        response?: { status?: number; headers?: Record<string, string>; data?: { message?: string } };
      };
      if (axErr?.response?.status === 429) {
        const retryAfter = axErr.response.headers?.["retry-after"];
        toast.error(
          retryAfter
            ? `Terlalu banyak percobaan login. Coba lagi dalam ${retryAfter} detik.`
            : "Terlalu banyak percobaan login. Tunggu sebentar sebelum mencoba lagi."
        );
        return;
      }
      const msg = axErr?.response?.data?.message ?? "Login failed";
      toast.error(msg);
    } finally {
      setLoading(false);
    }
  }

  return (
    <div className="flex min-h-screen items-center justify-center bg-muted/40 px-4">
      <Card className="w-full max-w-sm shadow-lg">
        <CardHeader className="space-y-1 text-center">
          <div className="mx-auto mb-2 flex h-12 w-12 items-center justify-center rounded-full bg-primary/10">
            <BookOpen className="h-6 w-6 text-primary" />
          </div>
          <CardTitle className="text-2xl font-bold">AltVerse Admin</CardTitle>
          <p className="text-sm text-muted-foreground">Sign in to your admin account</p>
        </CardHeader>
        <CardContent>
          <form onSubmit={handleSubmit} className="space-y-4">
            <div className="space-y-1">
              <Label htmlFor="email">Email</Label>
              <Input
                id="email"
                type="email"
                placeholder="admin@example.com"
                value={email}
                onChange={(e) => setEmail(e.target.value)}
                required
                autoFocus
              />
            </div>
            <div className="space-y-1">
              <Label htmlFor="password">Password</Label>
              <Input
                id="password"
                type="password"
                placeholder="••••••••"
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                required
              />
            </div>
            <Button type="submit" className="w-full" disabled={loading}>
              {loading ? "Signing in…" : "Sign In"}
            </Button>
          </form>
        </CardContent>
      </Card>
    </div>
  );
}
