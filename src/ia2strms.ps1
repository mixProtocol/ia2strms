# --- Configuration Variables ---
$XmlUrl = "https://example.com/data/playlist.xml"
$OutputDirectory = "C:\Output\StreamFiles"
$XPath = "//file" 
$NameAttribute = "name"

# --- Script Logic ---
Write-Host "Starting XML processing..."
Write-Host "URL: $XmlUrl"

# 1. Create the output directory if it doesn't exist
if (-not (Test-Path -Path $OutputDirectory)) {
    Write-Host "Creating output directory: $OutputDirectory"
    New-Item -Path $OutputDirectory -ItemType Directory | Out-Null
}

# Download the XML content
Write-Host "Downloading XML content..."
try {
    # Use Invoke-RestMethod for direct object conversion, or Invoke-WebRequest if the XML is complex/large
    $XmlData = Invoke-RestMethod -Uri $XmlUrl
}
catch {
    Write-Host "ERROR: Could not retrieve XML from $XmlUrl. Check the URL and your internet connection." -ForegroundColor Red
    return
}

# Select the target nodes/objects using XPath
Write-Host "Parsing XML and selecting nodes with XPath: $XPath"
try {
    # Select-Xml is robust for XPath queries
    $Nodes = Select-Xml -Xml $XmlData -XPath $XPath
}
catch {
    Write-Host "ERROR: Failed to parse XML structure. Check the XPath query: '$XPath'" -ForegroundColor Red
    return
}

# Loop through each selected node, extract the name, and write the file
$FileCount = 0
foreach ($Node in $Nodes) {
    # Get the value of the specified attribute (e.g., 'name')
    $FileNameBase = $Node.Node.Attributes.$NameAttribute.Value

    if (-not [string]::IsNullOrWhiteSpace($FileNameBase)) {
        # Construct the final filename with the .strm suffix
        $FileName = "$($FileNameBase).strm"
        
        # Construct the full path
        $OutputPath = Join-Path -Path $OutputDirectory -ChildPath $FileName
        
        # In this specific scenario, you want the content of the file to be the name attribute itself.
        $Content = $FileNameBase
        
        # Write the content to the new file
        $Content | Set-Content -Path $OutputPath -Force
        $FileCount++
    }
}

Write-Host "---"
Write-Host "Processing Complete." -ForegroundColor Green
Write-Host "Successfully created $FileCount .strm files in $OutputDirectory" -ForegroundColor Green