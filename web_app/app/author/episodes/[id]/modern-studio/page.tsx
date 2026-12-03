import { Suspense } from 'react';
import { ModernStudio } from '@/components/studio/modern/modern-studio';
export default function ModernStudioPage() { return <Suspense fallback={<p>Memuat Studio Modern...</p>}><ModernStudio /></Suspense>; }
